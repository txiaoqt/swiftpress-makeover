import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
const ts = createRequire(import.meta.url)('typescript')
function load(path, dependencies = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, require: name => { assert.ok(Object.hasOwn(dependencies, name), name); return dependencies[name] },
    URL, TextDecoder, Uint8Array, Response })
  return exports
}
const discovery = load('./abandoned-draft-storage-discovery.ts')
const cleanup = load('./abandoned-draft-eventual-cleanup.ts', { './abandoned-draft-storage-discovery': discovery })
const { versionedStorageRemoval } = load('./abandoned-draft-versioned-storage.ts')
const id = '11111111-1111-4111-8111-111111111111'
const claim = { protocol: 2, policy: 'eventual_observation', execution_id: id, attempt_id: id, claim_id: id,
  object_id: id, storage_version: 'version-1', bytes: 12, bucket: 'order-files', path: `registered/customer/draft/1/${id}` }
const object = { id, bucket_id: 'order-files', name: claim.path, version: 'version-1', metadata: { size: 12 } }
const json = (data, status = 200) => new Response(JSON.stringify(data), { status })
function provider(options = {}) {
  const calls = []
  let current = structuredClone(object)
  const transport = versionedStorageRemoval('https://storage.example.invalid', 'synthetic-test-key', async (url, init) => {
    calls.push({ url, ...init })
    if (url.endsWith('/version')) { const version = options.version ?? '1.80.2'; return new Response(version, { headers: { 'content-length': String(version.length) } }) }
    if (url.endsWith('/bucket/order-files')) return json({ id: 'order-files', public: options.public ?? false }, options.bucketStatus ?? 200)
    assert.equal(init.method, 'DELETE')
    const body = JSON.parse(init.body)
    assert.deepEqual(body, { prefixes: [{ path: claim.path, versionId: claim.storage_version }] })
    if (options.failure) throw Error('ambiguous timeout')
    if (options.response) return options.response()
    // A deterministic provider-contract double, not hosted deletion evidence.
    const deleted = current?.version === body.prefixes[0].versionId ? [current] : []
    if (deleted.length) current = null
    return json(deleted)
  })
  return { transport, calls, replace: () => { current = { ...object, id: '22222222-2222-4222-8222-222222222222', version: 'version-2' } }, current: () => current }
}
function flow(p = provider()) {
  const observations = []
  let admitted = true
  const port = {
    available: p.transport.available,
    claim: async () => admitted ? claim : null,
    info: async () => ({ data: { id, version: claim.storage_version, name: claim.path, bucketId: claim.bucket, size: claim.bytes }, error: null }),
    recheck: async () => true,
    remove: p.transport.remove,
    absent: async () => p.current() === null ? { http_status: 400, status: 404, code: 'NoSuchKey' } : null,
    observe: async (c, outcome, evidence) => { observations.push({ c, outcome, evidence: structuredClone(evidence) }); admitted = false; return true },
  }
  return { p, port, observations, run: () => cleanup.executeEventualCleanup(port, new AbortController().signal) }
}
test('version-pinned deletion, independent absence and durable completion occur in order', async () => {
  const f = flow(), order = []
  for (const name of ['recheck', 'remove', 'absent', 'observe']) {
    const fn = f.port[name]; f.port[name] = async (...args) => { order.push(name); return fn(...args) }
  }
  assert.equal((await f.run()).status, 'operationally_absent')
  assert.deepEqual(order, ['recheck', 'remove', 'absent', 'observe'])
  assert.equal(f.observations[0].evidence.absent, true)
  assert.equal(f.observations[0].evidence.physical_erasure, false)
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
  assert.equal((await f.run()).status, 'idle')
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
})
test('Supabase Storage v1.89.13 authorizes only one exact-version DELETE', async () => {
  const f = flow(provider({ version: '1.89.13' }))
  assert.equal(await f.p.transport.available(), true)
  assert.equal((await f.run()).status, 'operationally_absent')
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
  assert.equal(f.observations[0].evidence.physical_erasure, false)
})

test('Supabase Storage v1.89.13 refuses replacement and never deletes it', async () => {
  const f = flow(provider({ version: '1.89.13' }))
  f.port.recheck = async () => { f.p.replace(); return true }
  assert.equal((await f.run()).status, 'identity_mismatch')
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
  assert.equal(f.p.current().version, 'version-2')
})

test('Supabase Storage unknown future release fails closed before any claim or DELETE', async () => {
  const f = flow(provider({ version: '1.89.14' }))
  let claims = 0
  f.port.claim = async () => { claims++; return claim }
  assert.equal((await f.run()).status, 'unavailable')
  assert.equal(claims, 0)
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 0)
})

test('replacement between final DB recheck and DELETE is never removed', async () => {
  const f = flow()
  f.port.recheck = async () => { f.p.replace(); return true }
  assert.equal((await f.run()).status, 'identity_mismatch')
  assert.equal(f.p.current().version, 'version-2')
  assert.equal(f.observations[0].evidence.absent, false)
})
test('replacement after targeted deletion prevents completion without a second DELETE', async () => {
  const f = flow(), remove = f.port.remove
  f.port.remove = async c => { const result = await remove(c); f.p.replace(); return result }
  assert.equal((await f.run()).status, 'uncertain')
  assert.equal(f.p.current().version, 'version-2')
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
})
for (const options of [{ version: '1.70.3' }, { version: '1.80.3' }, { public: true }, { bucketStatus: 403 }]) {
  test(`unqualified provider stops before claim and DELETE: ${JSON.stringify(options)}`, async () => {
    const f = flow(provider(options)); let claims = 0
    f.port.claim = async () => { claims++; return claim }
    assert.equal((await f.run()).status, 'unavailable')
    assert.equal(claims, 0); assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 0)
  })
}
for (const patch of [{ id: 'replacement' }, { version: 'replacement' }, { bucket_id: 'other' }, { name: 'other' }, { metadata: { size: 13 } }]) {
  test(`provider acknowledgement must identify the exact object: ${JSON.stringify(patch)}`, async () => {
    const f = flow(provider({ response: () => json([{ ...object, ...patch }]) }))
    assert.equal((await f.run()).status, 'uncertain')
    assert.equal(f.observations[0].evidence.absent, false)
  })
}
for (const response of [() => json({}, 500), () => new Response('bad json'), () => json([object, object]), () => new Response('x'.repeat(16385))]) {
  test('malformed, oversized, partial or failed provider response never completes or retries', async () => {
    const f = flow(provider({ response }))
    const [result] = await Promise.allSettled([f.run()])
    if (result.status === 'fulfilled') assert.notEqual(result.value.status, 'operationally_absent')
    else assert.match(result.reason.message, /JSON|Oversized|Unexpected/)
    assert.equal(f.observations[0].outcome, 'uncertain')
    assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
    await f.run(); assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
  })
}
test('explicit denial records rejection once and requires a separately reviewed recovery', async () => {
  const f = flow(provider({ response: () => json({ code: 'AccessDenied' }, 403) }))
  assert.equal((await f.run()).status, 'rejected'); await f.run()
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
})
test('lost DELETE response is uncertain and never replayed', async () => {
  const f = flow(provider({ failure: true }))
  await assert.rejects(f.run(), /timeout/)
  assert.equal(f.observations[0].outcome, 'uncertain'); await f.run()
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
})
test('absence probe timeout after DELETE cannot become success', async () => {
  const f = flow(); f.port.absent = async () => { throw Error('probe timeout') }
  await assert.rejects(f.run(), /probe timeout/)
  assert.equal(f.observations[0].outcome, 'uncertain')
  assert.equal(f.observations[0].evidence.absent, false)
})
test('database finalization failure preserves the unresolved claim', async () => {
  const f = flow(); f.port.observe = async () => false
  await assert.rejects(f.run(), /preserve lease/)
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 1)
})
test('outstanding writer or new protection blocks all deletion', async () => {
  const f = flow(); f.port.recheck = async () => false
  assert.equal((await f.run()).status, 'protected')
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 0)
})
test('legacy paths cannot be promoted to managed claims', async () => {
  const f = flow(); f.port.claim = async () => ({ ...claim, path: 'walk-in/session/submission/1' })
  await assert.rejects(f.run(), /Invalid/)
  assert.equal(f.p.calls.filter(c => c.method === 'DELETE').length, 0)
})
test('interruption before admission dispatches no request', async () => {
  const f = flow(), a = new AbortController(); a.abort()
  await assert.rejects(cleanup.executeEventualCleanup(f.port, a.signal))
  assert.equal(f.p.calls.length, 0)
})
test('original completion never fabricates preview completion', async () => {
  const f = flow(); await f.run()
  assert.equal(f.observations.length, 1)
  assert.equal(f.observations[0].c.path, claim.path)
  assert.equal(f.observations[0].c.attempt_id, claim.attempt_id)
})

for (const absence of [null, { status: 404, code: '404' }, { status: 403, code: 'NoSuchKey' }, { status: 404, code: 'NoSuchBucket' }]) {
  test(`ambiguous or unauthorized info result is never absence: ${JSON.stringify(absence)}`, async () => {
    const f = flow(); f.port.absent = async () => absence
    assert.equal((await f.run()).status, 'uncertain')
    assert.equal(f.observations[0].evidence.absent, false)
  })
}

for (const [http, data, expected] of [
  [400, { statusCode: '404', code: 'NoSuchKey' }, true],
  [404, { statusCode: '404', code: 'NoSuchKey' }, true],
  [403, { statusCode: '404', code: 'NoSuchKey' }, false],
  [400, { statusCode: '404', code: 'NoSuchBucket' }, false],
  [404, { statusCode: '404' }, false],
  [400, { statusCode: '400', code: 'AccessDenied' }, false],
  [200, {}, false],
]) {
  test('authenticated info envelope is explicit and authorized: ' + JSON.stringify([http, data]), async () => {
    const requests = []
    const t = versionedStorageRemoval('https://storage.example.invalid', 'synthetic-test-key', async (url, init) => {
      requests.push({ url, init })
      if (url.endsWith('/version')) return new Response('1.80.2', { headers: { 'content-length': '6' } })
      if (url.endsWith('/bucket/order-files')) return json({ id: 'order-files', public: false })
      assert.ok(url.includes('/object/info/authenticated/order-files/'))
      assert.equal(init.headers.Authorization, 'Bearer synthetic-test-key')
      return json(data, http)
    })
    assert.equal(await t.available(), true)
    assert.equal((await t.absent(claim)) !== null, expected)
    assert.equal(requests.length, 3)
  })
}
