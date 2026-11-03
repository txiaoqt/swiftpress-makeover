import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
const ts = createRequire(import.meta.url)('typescript')
function load(file, dependencies = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(file, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, Date, require: name => {
    assert.ok(Object.hasOwn(dependencies, name), name)
    return dependencies[name]
  } })
  return exports
}
const discovery = load('./abandoned-draft-storage-discovery.ts')
const { executeFileRetentionCleanup: execute, parseRetentionClaim: parse, parseRetentionCoordination } =
  load('./file-retention-cleanup.ts', { './abandoned-draft-storage-discovery': discovery })
const { canContinueRegisteredDraft } = load('./draft-retention-state.ts')
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
const claim = () => ({ protocol: 1, cohort: 'retention', bucket: 'order-files', path: `registered/${id(1)}/${id(2)}/1/${id(3)}`,
  submission_id: id(2), order_id: id(4), object_id: id(5), storage_version: 'synthetic-1', bytes: 7,
  claim_id: id(6), dispatch_before: new Date(Date.now() + 30000).toISOString() })
function fixture(overrides = {}) {
  const c = claim(), calls = [], records = []
  const port = {
    available: async () => true, claim: async () => c,
    info: async () => ({ data: { bucketId: 'order-files', name: c.path, id: c.object_id, version: c.storage_version, size: c.bytes }, error: null }),
    dispatch: async () => { calls.push('dispatch'); return true },
    remove: async () => { calls.push('DELETE'); return { outcome: 'acknowledged', response: { status: 200, objects: [
      { id: c.object_id, version: c.storage_version, name: c.path, bucket_id: c.bucket, metadata: { size: c.bytes } },
    ] } } },
    absent: async () => ({ http_status: 400, status: 404, code: 'NoSuchKey' }),
    record: async (_c, outcome, evidence) => { records.push({ outcome, evidence }); return true }, ...overrides,
  }
  return { c, port, calls, records }
}
test('separate contract binds completed revisions to order and original/preview paths to submission', () => {
  const c = claim()
  assert.ok(parse(c))
  assert.ok(parse({ ...c, path: `tarpaulin-revisions/${c.order_id}/${id(9)}.pdf` }))
  assert.ok(parse({ ...c, path: `validation-previews/registered/${c.submission_id}/${id(9)}.pdf`, order_id: null }))
  for (const patch of [{ cohort: 'abandoned' }, { bucket: 'public' }, { extra: true }, { order_id: null, path: `tarpaulin-revisions/${id(4)}/${id(9)}.pdf` },
    { path: `tarpaulin-revisions/${id(8)}/${id(9)}.pdf` }, { submission_id: id(7) }, { storage_version: '' }, { bytes: -1 }]) {
    assert.equal(parse({ ...c, ...patch }), null)
  }
})
test('unqualified provider and malformed authority never reach dispatch', async () => {
  let claims = 0
  const f = fixture({ available: async () => false, claim: async () => { claims++; return claim() } })
  assert.equal((await execute(f.port, new AbortController().signal)).status, 'unavailable')
  assert.equal(claims, 0)
  await assert.rejects(execute({ ...f.port, available: async () => true, claim: async () => ({}) }, new AbortController().signal), /Invalid file retention claim/)
  assert.equal(f.calls.length, 0)
})
test('replacement generation or wrong object identity prevents destructive dispatch', async () => {
  for (const info of [{ version: 'replacement' }, { id: id(99) }, { size: 8 }]) {
    const f = fixture()
    f.port.info = async () => ({ data: { bucketId: 'order-files', name: f.c.path, id: f.c.object_id, version: f.c.storage_version, size: 7, ...info }, error: null })
    await execute(f.port, new AbortController().signal)
    assert.equal(f.calls.length, 0)
    assert.equal(f.records[0].outcome, 'identity_mismatch')
  }
})
test('fresh database refusal, expired permit, or absent object never sends DELETE', async () => {
  for (const mode of ['refused', 'expired', 'missing']) {
    const f = fixture()
    if (mode === 'refused') f.port.dispatch = async () => false
    if (mode === 'expired') f.c.dispatch_before = new Date(Date.now() - 1).toISOString()
    if (mode === 'missing') f.port.info = async () => ({ data: null, error: { code: 'NoSuchKey' } })
    await execute(f.port, new AbortController().signal)
    assert.ok(!f.calls.includes('DELETE'))
    assert.equal(f.records[0].evidence.absent, false)
  }
})
test('acknowledged exact removal records authorized API absence without claiming physical erasure', async () => {
  const f = fixture()
  assert.equal((await execute(f.port, new AbortController().signal)).status, 'operationally_absent')
  assert.deepEqual(f.calls, ['dispatch', 'DELETE'])
  assert.equal(f.records[0].outcome, 'acknowledged')
  assert.equal(f.records[0].evidence.absent, true)
  assert.equal(f.records[0].evidence.physical_erasure, false)
})
test('ambiguous provider response or absence failure requires review and never repeats DELETE', async () => {
  for (const mode of ['timeout', 'uncertain', 'rejected', 'absence-failure']) {
    const f = fixture()
    if (mode === 'timeout') f.port.remove = async () => { f.calls.push('DELETE'); throw Error('network lost') }
    if (mode === 'uncertain' || mode === 'rejected') f.port.remove = async () => { f.calls.push('DELETE'); return { outcome: mode, response: {} } }
    if (mode === 'absence-failure') f.port.absent = async () => { throw Error('probe failed') }
    assert.equal((await execute(f.port, new AbortController().signal)).status, 'review')
    assert.equal(f.calls.filter(x => x === 'DELETE').length, 1)
    assert.equal(f.records[0].evidence.absent, false)
    // Simulate durable DB refusal of a second claim after restart.
    f.port.claim = async () => null
    assert.equal((await execute(f.port, new AbortController().signal)).status, 'idle')
    assert.equal(f.calls.filter(x => x === 'DELETE').length, 1)
  }
})
test('record failure is reported for recovery after a single dispatch', async () => {
  const f = fixture({ record: async () => false })
  await assert.rejects(execute(f.port, new AbortController().signal), /requires recovery/)
  assert.equal(f.calls.filter(x => x === 'DELETE').length, 1)
})
test('rollout accepts only missing RPC codes; malformed, expired, and denied responses fail closed', () => {
  assert.equal(canContinueRegisteredDraft({ data: null, error: { code: 'PGRST202' } }), true)
  assert.equal(canContinueRegisteredDraft({ data: null, error: { code: '42883' } }), true)
  assert.equal(canContinueRegisteredDraft({ data: { protocol: 1, can_continue: true }, error: null }), true)
  for (const result of [{ data: null, error: { code: '42501' } }, { data: null, error: null },
    { data: { protocol: 1, can_continue: false }, error: null }, { data: { protocol: 1, can_continue: 'true' }, error: null }]) {
    assert.equal(canContinueRegisteredDraft(result), false)
  }
  assert.equal(parseRetentionCoordination({ protocol: 1, state: 'observed', expired: 10, observed: 10 }), true)
  assert.equal(parseRetentionCoordination({ protocol: 1, state: 'observed', expired: 11, observed: 0 }), false)
})
