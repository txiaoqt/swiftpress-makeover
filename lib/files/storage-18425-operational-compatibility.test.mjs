import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
function load(path, mocks = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, {
    exports, URL, Response, TextDecoder, Uint8Array, Date, AbortSignal,
    require: name => { assert.ok(Object.hasOwn(mocks, name), name); return mocks[name] },
  })
  return exports
}
const { versionedStorageRemoval } = load('./abandoned-draft-versioned-storage.ts')
const { executeFileRetentionCleanup } = load('./file-retention-cleanup.ts', {
  './abandoned-draft-storage-discovery': {
    catalogIdentity: (data, path, id) => data?.name === path && data?.id === id
      ? { path, object_id: id, storage_version: data.version, bytes: data.size } : null,
  },
})
const uuid = n => `00000000-0000-4000-8000-${String(n).padStart(12,'0')}`
const claim = {
  protocol: 1, cohort: 'retention', bucket: 'order-files',
  submission_id: uuid(2), order_id: uuid(3), claim_id: uuid(4),
  object_id: uuid(5), storage_version: 'synthetic-generation-1', bytes: 9,
  path: `registered/${uuid(1)}/${uuid(2)}/1/${uuid(6)}`,
  dispatch_before: new Date(Date.now() + 60_000).toISOString(),
}
const acknowledged = { id: claim.object_id, bucket_id: claim.bucket, name: claim.path,
  version: claim.storage_version, metadata: { size: claim.bytes } }
const json = (data, status = 200) => new Response(JSON.stringify(data), { status })
function api({ version = '1.84.25', header = String(version.length), privateBucket = true,
  deleteResponse = () => json([acknowledged]), infoResponse = () => json({ statusCode: '404', code: 'NoSuchKey' }, 404) } = {}) {
  const calls = []
  const fetcher = async (url, options = {}) => {
    calls.push({ url, method: options.method, body: options.body })
    if (url.endsWith('/version')) return new Response(version, { headers: { 'content-length': header } })
    if (url.endsWith('/bucket/order-files')) return json({ id: 'order-files', public: !privateBucket })
    if (url.includes('/object/info/authenticated/order-files/')) return infoResponse()
    assert.equal(options.method, 'DELETE')
    assert.deepEqual(JSON.parse(options.body), { prefixes: [{ path: claim.path, versionId: claim.storage_version }] })
    return deleteResponse()
  }
  return { calls, cleaner: versionedStorageRemoval('https://storage.example.invalid', 'fake-secret', fetcher) }
}
for (const version of ['1.80.2','1.84.25','1.100.1-version.1']) {
  test(`version ${version}: authorized private-bucket, exact-generation operational flow`, async () => {
    const { cleaner, calls } = api({ version })
    assert.equal(await cleaner.available(), true)
    assert.equal((await cleaner.remove(claim)).outcome, 'acknowledged')
    assert.equal((await cleaner.absent(claim)).code, 'NoSuchKey')
    assert.equal(calls.filter(c => c.method === 'DELETE').length, 1)
  })
}
for (const version of ['1.84.26', '1.84.24', '1.80.3', '1.84.25\n', '1.84.251', '']) {
  test(`reject unsupported or malformed version ${JSON.stringify(version)}`, async () => {
    const { cleaner, calls } = api({ version })
    assert.equal(await cleaner.available(), false)
    assert.equal(calls.length, 1)
    await assert.rejects(cleaner.remove(claim), /unavailable/i)
    assert.equal(calls.filter(c => c.method === 'DELETE').length, 0)
  })
}
test('content-length mismatch and public bucket fail closed', async () => {
  for (const options of [{ header: '6' }, { header: '8' }, { privateBucket: false }]) {
    const { cleaner, calls } = api(options)
    assert.equal(await cleaner.available(), false)
    assert.equal(calls.filter(c => c.method === 'DELETE').length, 0)
  }
})
test('empty exact-version result never deletes a replacement', async () => {
  const { cleaner, calls } = api({ deleteResponse: () => json([]) })
  assert.equal(await cleaner.available(), true)
  assert.equal((await cleaner.remove(claim)).outcome, 'identity_mismatch')
  assert.equal(calls.filter(c => c.method === 'DELETE').length, 1)
})
test('mismatched acknowledgement is never accepted', async () => {
  for (const response of [
    { ...acknowledged, version: 'replacement' },
    { ...acknowledged, metadata: { size: 10 } },
    { ...acknowledged, id: uuid(9) },
  ]) {
    const { cleaner } = api({ deleteResponse: () => json([response]) })
    assert.equal(await cleaner.available(), true)
    assert.equal((await cleaner.remove(claim)).outcome, 'uncertain')
  }
})
test('lost response is not retried by the operational adapter', async () => {
  let attempts = 0
  const { cleaner, calls } = api({ deleteResponse: () => { attempts++; throw new Error('response lost') } })
  assert.equal(await cleaner.available(), true)
  await assert.rejects(cleaner.remove(claim), /response lost/)
  assert.equal(attempts, 1)
  assert.equal(calls.filter(c => c.method === 'DELETE').length, 1)
})
test('catalog absence with backing bytes remaining reports only operational absence, never physical erasure', async () => {
  const { cleaner, calls } = api()
  let recorded = null, allowsClaim = true
  const port = {
    available: cleaner.available,
    claim: async () => allowsClaim ? claim : null,
    info: async () => ({data: { id: claim.object_id, name: claim.path, version: claim.storage_version, size: claim.bytes }, error: null}),
    dispatch: async () => true,
    remove: cleaner.remove,
    absent: cleaner.absent,
    record: async (c, outcome, evidence) => { recorded = { outcome, evidence }; allowsClaim = false; return true },
  }
  const result = await executeFileRetentionCleanup(port, new AbortController().signal)
  assert.equal(result.status, 'operationally_absent')
  assert.equal(recorded.evidence.physical_erasure, false)
  assert.equal(recorded.evidence.absent, true)
  assert.equal(calls.filter(c => c.method === 'DELETE').length, 1)
  assert.equal((await executeFileRetentionCleanup(port, new AbortController().signal)).status, 'idle')
  assert.equal(calls.filter(c => c.method === 'DELETE').length, 1)
})
test('candidate SQL does not accelerate existing 15-minute CP03A schedule', () => {
  const sql = readFileSync(new URL('../../supabase/migrations/20261201160000_trusted_file_retention.sql', import.meta.url), 'utf8')
  assert.doesNotMatch(sql, /EXECUTE\s+[^\n]*cron\.alter_job/i)
  assert.match(sql, /Preserve the existing bounded CP03A cron cadence/)
})
