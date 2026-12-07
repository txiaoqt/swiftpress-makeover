import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
const ts = createRequire(import.meta.url)('typescript')
function load(path, dependencies = {}, context = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, require: name => { assert.ok(Object.hasOwn(dependencies, name), name); return dependencies[name] },
    URL, TextDecoder, Uint8Array, Response, ...context })
  return exports
}
const discovery = load('./abandoned-draft-storage-discovery.ts')
const contract = load('./abandoned-draft-contract.ts', { './lifecycle-core': load('./lifecycle-core.ts'), './draft-object-identity': load('./draft-object-identity.ts') })
const { executeHistoricalCleanup, parseHistoricalClaim } = load('./abandoned-draft-historical-cleanup.ts', { './abandoned-draft-storage-discovery': discovery })
const { versionedStorageRemoval } = load('./abandoned-draft-versioned-storage.ts')
const id = n => '00000000-0000-4000-8000-' + String(n).padStart(12, '0')
const claim = { protocol: 1, policy: 'historical_qa_risk_accepted', provider_writer_closure: false, bucket: 'order-files',
  authorization_id: id(1), claim_id: id(2), file_id: id(3), generation: 1,
  path: 'walk-in/legacy/draft/1', object_id: id(4), storage_version: 'version-1', bytes: 12 }
function fixture(overrides = {}) {
  let authorized = true, current = { id: claim.object_id, bucket_id: 'order-files', name: claim.path, version: 'version-1', metadata: { size: 12 } }
  const calls = [], observations = [], statuses = []
  const transport = versionedStorageRemoval('https://isolated.example.invalid', 'synthetic-only', async (url, init) => {
    calls.push(init.method)
    if (url.endsWith('/version')) return new Response('1.80.2', { headers: { 'content-length': '6' } })
    if (url.endsWith('/bucket/order-files')) return Response.json({ id: 'order-files', public: false })
    if (init.method === 'DELETE') {
      assert.deepEqual(JSON.parse(init.body), { prefixes: [{ path: claim.path, versionId: claim.storage_version }] })
      if (overrides.timeout) throw Error('ambiguous DELETE timeout')
      const result = current?.version === 'version-1' ? [current] : []
      if (result.length) current = null
      if (overrides.reappear) current = { id: id(5), bucket_id: 'order-files', name: claim.path, version: 'version-2', metadata: { size: 18 } }
      return Response.json(result, { status: overrides.rejected ? 403 : 200 })
    }
    assert.equal(init.method, 'GET')
    return current ? Response.json(current) : Response.json({ statusCode: '404', code: 'NoSuchKey' }, { status: 400 })
  })
  const port = {
    available: transport.available,
    claim: async () => { if (!authorized) return null; authorized = false; statuses.push('claimed'); return claim },
    info: async () => ({ data: current && { id: current.id, name: current.name, bucketId: current.bucket_id, version: current.version, size: current.metadata.size }, error: null }),
    dispatch: async () => { statuses.push('dispatched'); return true },
    remove: transport.remove, absent: transport.absent,
    record: async (c, outcome, evidence) => { observations.push({ c, outcome, evidence: structuredClone(evidence) }); return true },
  }
  return { port, calls, observations, statuses, replace: () => { current = { ...current, id: id(5), version: 'version-2' } },
    run: () => executeHistoricalCleanup(port, new AbortController().signal) }
}
test('historical QA uses exact-version transport and independent absence once', async () => {
  const f = fixture()
  assert.equal((await f.run()).status, 'operationally_absent')
  assert.deepEqual(f.statuses, ['claimed', 'dispatched'])
  assert.equal(f.calls.filter(c => c === 'DELETE').length, 1)
  assert.equal(f.observations[0].evidence.physical_erasure, false)
  assert.equal((await f.run()).status, 'idle')
  assert.equal(f.calls.filter(c => c === 'DELETE').length, 1)
})
for (const path of ['walk-in/legacy/submission/1', 'validation-previews/registered/submission/file.pdf']) {
  test('original and preview each require their own exact identity: ' + path, () => {
    assert.equal(parseHistoricalClaim({ ...claim, path }).path, path)
  })
}
for (const patch of [{ policy: 'eventual_observation' }, { provider_writer_closure: true }, { generation: 3 }, { generation: '1' },
  { file_id: 'bad' }, { object_id: 'bad' }, { path: '../file' }, { path: 'a//b' }, { bytes: -1 }, { bytes: 0.5 }, { storage_version: '' }]) {
  test('reject malformed or cross-policy claims ' + JSON.stringify(patch), () => assert.equal(parseHistoricalClaim({ ...claim, ...patch }), null))
}
test('fresh protection rejection (order/payment/analysis/write/retention) sends no DELETE', async () => {
  const f = fixture(); f.port.dispatch = async () => false
  assert.equal((await f.run()).objects, 0); assert.equal(f.calls.includes('DELETE'), false)
  assert.equal((await f.run()).status, 'idle')
})
test('fresh identity mismatch consumes authorization without deletion', async () => {
  const f = fixture(); f.replace()
  assert.equal((await f.run()).status, 'identity_mismatch'); assert.equal(f.calls.includes('DELETE'), false)
})
test('replacement between recheck and targeted DELETE survives', async () => {
  const f = fixture(); f.port.dispatch = async () => { f.replace(); return true }
  assert.equal((await f.run()).status, 'identity_mismatch'); assert.equal(f.calls.filter(c => c === 'DELETE').length, 1)
})
test('reappearance prevents acceptance and never automatically deletes its generation', async () => {
  const f = fixture({ reappear: true }); assert.equal((await f.run()).status, 'uncertain'); await f.run()
  assert.equal(f.observations[0].evidence.absent, false); assert.equal(f.calls.filter(c => c === 'DELETE').length, 1)
})
test('ambiguous timeout records uncertainty without retry', async () => {
  const f = fixture({ timeout: true }); await assert.rejects(f.run(), /ambiguous/); await f.run()
  assert.equal(f.observations[0].outcome, 'uncertain'); assert.equal(f.calls.filter(c => c === 'DELETE').length, 1)
})
test('rejection never invokes absence or retries', async () => {
  const f = fixture({ rejected: true }); f.port.absent = async () => { throw Error('Unexpected probe') }
  assert.equal((await f.run()).status, 'rejected'); await f.run(); assert.equal(f.calls.filter(c => c === 'DELETE').length, 1)
})
test('process interruption after durable dispatch cannot resubmit consumed generation', async () => {
  const f = fixture(); f.port.remove = async () => { throw Error('process interruption') }
  await assert.rejects(f.run(), /interruption/); assert.equal((await f.run()).status, 'idle')
  assert.equal(f.observations[0].outcome, 'uncertain')
})
test('failed database finalization retains claim and cannot repeat DELETE', async () => {
  const f = fixture(); f.port.record = async () => false
  await assert.rejects(f.run(), /never repeat DELETE/); assert.equal((await f.run()).status, 'idle')
  assert.equal(f.calls.filter(c => c === 'DELETE').length, 1)
})
test('invalid absence (unauthorized/generic 404) never completes', async () => {
  const f = fixture(); f.port.absent = async () => ({ http_status: 403, status: 404, code: 'NoSuchKey' })
  assert.equal((await f.run()).status, 'uncertain')
})
test('aborted invocation before claim performs no provider I/O', async () => {
  const f = fixture(), controller = new AbortController(); controller.abort()
  await assert.rejects(executeHistoricalCleanup(f.port, controller.signal)); assert.equal(f.calls.length, 0)
})
test('provider qualification failure prevents claiming a historical generation', async () => {
  const f = fixture(); f.port.available = async () => false; f.port.claim = async () => { throw Error('Unexpected claim') }
  assert.equal((await f.run()).status, 'unavailable')
})

// Real coordinator + historical executor + versioned transport, in-process
// provider/RPC doubles. This is wiring evidence, not a live Storage DELETE.
for (const accept of [true, false]) {
  test('coordinator wiring honors database absence acceptance: ' + accept, async () => {
    let current = true
    const calls = [], methods = []
    const admin = {
      rpc(name, args) {
        calls.push({ name, args })
        let data
        if (name === 'coordinate_abandoned_draft_cleanup') data = { protocol: 1, ready: false }
        else if (name === 'observe_abandoned_draft_reconciliation') data = { protocol: 1, authorizes_deletion: false, physical_absence: 'unverified', seeded: 0, observed: 0, present: 0, absent: 0, reappeared: 0, review: 0 }
        else if (name === 'claim_historical_qa_cleanup') data = claim
        else if (name === 'dispatch_historical_qa_cleanup') data = true
        else if (name === 'record_historical_qa_cleanup') data = { recorded: true, accepted_absence: accept }
        else throw Error('Unexpected RPC ' + name)
        const value = Promise.resolve({ data, error: null })
        return { abortSignal: () => value, then: value.then.bind(value) }
      },
      storage: { from: bucket => {
        assert.equal(bucket, 'order-files')
        return { info: async () => ({ data: { id: claim.object_id, name: claim.path, bucketId: bucket, version: claim.storage_version, size: claim.bytes }, error: null }) }
      } },
    }
    const request = async (url, init) => {
      methods.push(init.method)
      if (url.endsWith('/version')) return new Response('1.80.2', { headers: { 'content-length': '6' } })
      if (url.endsWith('/bucket/order-files')) return Response.json({ id: 'order-files', public: false })
      if (init.method === 'DELETE') {
        assert.deepEqual(JSON.parse(init.body), { prefixes: [{ path: claim.path, versionId: claim.storage_version }] })
        current = false
        return Response.json([{ id: claim.object_id, bucket_id: 'order-files', name: claim.path, version: claim.storage_version, metadata: { size: claim.bytes } }])
      }
      assert.equal(current, false)
      return Response.json({ code: 'NoSuchKey', statusCode: '404' }, { status: 400 })
    }
    const { runAbandonedDraftCoordinator } = load('./abandoned-draft-server.ts', {
    '../order/unsubmitted-cancellation-server': { reconcileCustomerOrderCancellation: async () => ({ status: 'idle' }) },
      './automatic-cleanup': load('./automatic-cleanup.ts'),
      'server-only': {},
      '../supabase/config': { getSupabasePublicConfig: () => ({ url: 'https://isolated.example.invalid' }) },
      '../supabase/admin': { createAdminClient: () => admin },
      './abandoned-draft-versioned-storage': { versionedStorageRemoval },
      './file-retention-cleanup': {
        executeFileRetentionCleanup: async () => assert.fail('Retention is disabled in this historical-only fixture'),
        parseRetentionCoordination: () => assert.fail('Retention is disabled in this historical-only fixture'),
      },
      './abandoned-draft-eventual-retry': {
        executeEventualRetry: async () => assert.fail('EVENTUAL is disabled in this historical-only fixture'),
      },
      './abandoned-draft-historical-cleanup': { executeHistoricalCleanup },
      './abandoned-draft-reconciliation': load('./abandoned-draft-reconciliation.ts'),
      './abandoned-draft-storage-discovery': discovery,
      './abandoned-draft-eventual-cleanup': {},
      './abandoned-draft-executor': {},
      './abandoned-draft-contract': contract,
    }, { fetch: request, AbortSignal, process: { env: { SUPABASE_SERVICE_ROLE_KEY: 'synthetic-only',
      SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'true', SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED: 'true',
      SWIFTPRESS_HISTORICAL_QA_CLEANUP_ENABLED: 'true' } } })
    const result = await runAbandonedDraftCoordinator()
    assert.equal(result.status, accept ? 'operationally_absent' : 'unavailable')
    assert.equal(methods.filter(m => m === 'DELETE').length, 1)
    assert.equal(calls.find(c => c.name === 'record_historical_qa_cleanup').args.p_authorization, claim.authorization_id)
    assert.equal(calls.some(c => c.name.includes('abandoned_operational')), false)
  })
}
