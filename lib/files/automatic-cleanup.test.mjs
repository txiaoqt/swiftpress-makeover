import nodeAssert from 'node:assert/strict'
import test, { after } from 'node:test'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
const ts = createRequire(import.meta.url)('typescript')
let assertions = 0
const assert = new Proxy(nodeAssert, { get: (target, key) => typeof target[key] === 'function'
  ? (...args) => { assertions++; return target[key](...args) } : target[key] })
after(() => console.log(`automatic-cleanup explicit assertions: ${assertions}`))
function load(file, dependencies = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(file, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, AbortSignal, Date, TextEncoder, require: key => dependencies[key] })
  return exports
}
const { oneObjectRemoval, runAutomaticCleanup } = load('./automatic-cleanup.ts')
const idle = { status: 'idle', objects: 0 }
const deleted = { status: 'operationally_absent', objects: 1 }
for (const preferred of ['retention', 'eventual']) {
  test(`${preferred} priority serves one category when both have eligible work`, async () => {
    const calls = []
    const run = name => async () => { calls.push(name); return deleted }
    assert.equal((await runAutomaticCleanup(preferred, run('retention'), run('eventual'), AbortSignal.timeout(1000))).objects, 1)
    assert.deepEqual(calls, [preferred])
  })
  test(`${preferred} idle falls through to the other eligible category`, async () => {
    const calls = []
    const run = name => async () => { calls.push(name); return name === preferred ? idle : deleted }
    assert.equal((await runAutomaticCleanup(preferred, run('retention'), run('eventual'), AbortSignal.timeout(1000))).objects, 1)
    assert.deepEqual(calls, [preferred, preferred === 'retention' ? 'eventual' : 'retention'])
  })
}
for (const status of ['review', 'unavailable', 'protected', 'retryable']) {
  test(`${status} stops this pass without attempting the other category`, async () => {
    let second = 0
    const result = await runAutomaticCleanup('retention', async () => ({ status, objects: 0 }), async () => { second++; return deleted }, AbortSignal.timeout(1000))
    assert.equal(result.status, status)
    assert.equal(second, 0)
  })
}
test('a category cannot conceal a destructive operation behind idle', async () => {
  let second = 0
  const result = await runAutomaticCleanup('retention', async () => ({ status: 'idle', objects: 1 }), async () => { second++; return deleted }, AbortSignal.timeout(1000))
  assert.equal(result.objects, 1)
  assert.equal(second, 0)
})
test('independent disabled gates are skipped', async () => {
  assert.equal((await runAutomaticCleanup('retention', null, async () => deleted, AbortSignal.timeout(1000))).objects, 1)
  assert.equal((await runAutomaticCleanup('eventual', async () => deleted, null, AbortSignal.timeout(1000))).objects, 1)
  assert.equal((await runAutomaticCleanup('retention', null, null, AbortSignal.timeout(1000))).status, 'idle')
})
test('shared removal budget also rejects concurrent requests from different categories', async () => {
  let calls = 0
  const wrap = oneObjectRemoval(), remove = async () => { calls++; return true }
  const results = await Promise.allSettled([wrap(remove)({}), wrap(remove)({})])
  assert.equal(calls, 1)
  assert.equal(results.filter(r => r.status === 'fulfilled').length, 1)
})
test('a lost DELETE response permanently consumes the invocation budget', async () => {
  let calls = 0
  const wrap = oneObjectRemoval(), remove = wrap(async () => { calls++; throw Error('lost response') })
  await assert.rejects(remove({}), /lost response/)
  await assert.rejects(remove({}), /budget exhausted/)
  assert.equal(calls, 1)
})
test('an expired execution budget cannot start the next category', async () => {
  let calls = 0
  const c = new AbortController()
  await assert.rejects(runAutomaticCleanup('retention', async () => { c.abort(); return idle }, async () => { calls++; return deleted }, c.signal))
  assert.equal(calls, 0)
})
test('thrown eligibility failures cannot fall through to deletion', async () => {
  let calls = 0
  await assert.rejects(runAutomaticCleanup('retention', async () => { throw Error('denied') }, async () => { calls++; return deleted }, AbortSignal.timeout(1000)), /denied/)
  assert.equal(calls, 0)
})

const discovery = load('./abandoned-draft-storage-discovery.ts')
const eventual = load('./abandoned-draft-eventual-cleanup.ts', { './abandoned-draft-storage-discovery': discovery })
const { executeEventualRetry } = load('./abandoned-draft-eventual-retry.ts', {
  './abandoned-draft-storage-discovery': discovery, './abandoned-draft-eventual-cleanup': eventual,
})
const id = n => '00000000-0000-4000-8000-' + String(n).padStart(12, '0')
for (const failure of ['timeout', 'uncertain', 'identity_mismatch']) {
  test(`actual eventual executor sends one DELETE and reports review after ${failure}`, async () => {
    let deletes = 0, observations = 0
    const claim = { protocol: 3, policy: 'eventual_observation', bucket: 'order-files', source_type: 'legacy',
      path: `registered/${id(1)}/${id(2)}/1/${id(3)}`, submission_id: id(2), execution_id: id(4),
      attempt_id: id(5), claim_id: id(6), object_id: id(7), storage_version: 'generation-1', bytes: 7,
      probe_only: false, dispatch_before: new Date(Date.now() + 30000).toISOString() }
    const port = {
      available: async () => true, claim: async () => claim,
      info: async () => ({ data: { id: claim.object_id, name: claim.path, bucketId: 'order-files', version: claim.storage_version, size: 7 }, error: null }),
      dispatch: async () => true,
      remove: async () => { deletes++; if (failure === 'timeout') throw Error('timeout'); return { outcome: failure, response: null } },
      absent: async () => { throw Error('uncertain DELETE cannot justify absence') },
      observe: async (_claim, outcome, evidence) => { observations++; assert.equal(evidence.physical_erasure, false); assert.equal(evidence.absent, false); assert.ok(['uncertain', 'identity_mismatch'].includes(outcome)); return true },
    }
    assert.equal((await executeEventualRetry(port, AbortSignal.timeout(1000))).status, 'review')
    assert.equal(deletes, 1)
    assert.equal(observations, 1)
  })
}
