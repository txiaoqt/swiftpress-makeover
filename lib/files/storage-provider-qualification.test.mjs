import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
function load(name, dependencies = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(name, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, URL, Date, TextDecoder, Uint8Array, require: key => {
    assert.ok(Object.hasOwn(dependencies, key)); return dependencies[key]
  } })
  return exports
}
const { versionedStorageRemoval } = load('./abandoned-draft-versioned-storage.ts')
const discovery = load('./abandoned-draft-storage-discovery.ts')
const { executeFileRetentionCleanup } = load('./file-retention-cleanup.ts', { './abandoned-draft-storage-discovery': discovery })

for (const version of ['1.84.24', '1.84.26', '1.85.0', '2.0.0', '1.100.1-version.0', '1.100.1-version.2', '1.100.2-version.1']) {
  test(`unqualified Storage ${version} cannot claim, dispatch or delete through retention`, async () => {
    const requests = []
    const removal = versionedStorageRemoval('https://isolated.invalid', 'synthetic-only', async (url, init) => {
      requests.push({ url, method: init.method })
      assert.ok(url.endsWith('/version'))
      return new Response(version, { headers: { 'content-length': String(version.length) } })
    })
    const never = async () => { assert.fail('Unqualified provider reached destructive authority') }
    const result = await executeFileRetentionCleanup({ available: removal.available, claim: never, info: never,
      dispatch: never, remove: never, absent: never, record: never }, AbortSignal.timeout(1000))
    assert.equal(result.status, 'unavailable')
    assert.equal(result.objects, 0)
    assert.equal(requests.length, 1)
    assert.equal(requests[0].method, 'GET')
    await assert.rejects(() => removal.remove({ path: 'synthetic/file', storage_version: 'synthetic-version' }), /unavailable/)
  })
}
test('the retained 1.80.2 private-bucket handshake still qualifies', async () => {
  const removal = versionedStorageRemoval('https://isolated.invalid', 'synthetic-only', async url => {
    if (url.endsWith('/version')) return new Response('1.80.2', { headers: { 'content-length': '6' } })
    assert.ok(url.endsWith('/bucket/order-files'))
    return Response.json({ id: 'order-files', public: false })
  })
  assert.equal(await removal.available(), true)
})

test('the qualified hosted 1.100.1-version.1 build requires a private bucket', async () => {
  for (const isPublic of [false, true]) {
    const removal = versionedStorageRemoval('https://isolated.invalid', 'synthetic-only', async url => {
      if (url.endsWith('/version')) return new Response('1.100.1-version.1', { headers: { 'content-length': '17' } })
      assert.ok(url.endsWith('/bucket/order-files'))
      return Response.json({ id: 'order-files', public: isPublic })
    })
    assert.equal(await removal.available(), !isPublic)
  }
})

for (const [body, length] of [['1.100.1-version.1', '7'], ['1.100.1-version.1', '017'], ['1.100.1-version.1\n', '17'], ['1.100.1-version.1x', '17']]) {
  test(`version framing rejects ${JSON.stringify(body)} with declared length ${length}`, async () => {
    const removal = versionedStorageRemoval('https://isolated.invalid', 'synthetic-only', async url => {
      assert.ok(url.endsWith('/version'), 'Malformed version reached bucket or deletion authority')
      return new Response(body, { headers: { 'content-length': length } })
    })
    if (body.length > 17) await assert.rejects(() => removal.available(), /Oversized Storage response/)
    else assert.equal(await removal.available(), false)
  })
}
