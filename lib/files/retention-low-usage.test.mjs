import assert from 'node:assert/strict'
import test from 'node:test'
import vm from 'node:vm'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
const ts = createRequire(import.meta.url)('typescript')
function load(name, deps = {}, globals = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(name, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, AbortSignal, TextEncoder, Date, URL, process: { env: {} },
    require: key => { assert.ok(Object.hasOwn(deps, key), key); return deps[key] }, ...globals })
  return exports
}
const core = load('./lifecycle-core.ts'), identity = load('./draft-object-identity.ts')
const automatic = load('./automatic-cleanup.ts')
const contract = load('./abandoned-draft-contract.ts', { './lifecycle-core': core, './draft-object-identity': identity })

test('production defaults are one file, one object, 30 seconds; larger saved values fail closed', () => {
  assert.equal(JSON.stringify(contract.readAbandonedDraftLimits({ NODE_ENV: 'production' })), JSON.stringify({ files: 1, objects: 1, durationMs: 30000 }))
  for (const values of [
    { SWIFTPRESS_ABANDONED_DRAFT_FILE_LIMIT: '5' },
    { SWIFTPRESS_ABANDONED_DRAFT_OBJECT_LIMIT: '2' },
    { SWIFTPRESS_ABANDONED_DRAFT_DURATION_MS: '30001' },
  ]) assert.equal(contract.readAbandonedDraftLimits({ NODE_ENV: 'production', ...values }), null)
  assert.equal(contract.readAbandonedDraftLimits({ NODE_ENV: 'production', SWIFTPRESS_ABANDONED_DRAFT_DURATION_MS: '10000' }).durationMs, 10000)
})

function server({ invalidLimits = false, recordAtDeadline = false, ready = false, rpcError, cleanupStatus, maintenance = false, category = 'retention', cancellationStatus = 'idle', cancellationDuration = 0 } = {}) {
  const calls = [], timers = []
  let now = 0, recordSignal
  const env = { ...(maintenance ? { SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED: 'true' } : {}), SWIFTPRESS_ABANDONED_DRAFT_DAILY_SCAN_ENABLED: 'true', NODE_ENV: 'production', SWIFTPRESS_FILE_RETENTION_MAINTENANCE_ENABLED: 'true',
    SWIFTPRESS_FILE_RETENTION_CLEANUP_ENABLED: 'true', SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'true',
    // Both independently gated categories now share the same maintenance invocation.
    SWIFTPRESS_ABANDONED_DRAFT_EVENTUAL_CLEANUP_ENABLED: 'true',
    ...(invalidLimits ? { SWIFTPRESS_ABANDONED_DRAFT_FILE_LIMIT: '5' } : {}) }
  const signalClock = {
    any: signals => AbortSignal.any(signals),
    timeout: ms => { const c = new AbortController(); timers.push({ at: now + ms, controller: c }); return c.signal },
  }
  const advance = at => { now = at; for (const t of timers) if (t.at <= now) t.controller.abort() }
  const mod = load('./abandoned-draft-server.ts', {
    '../order/unsubmitted-cancellation-server': {
      reconcileCustomerOrderCancellation: async () => {
        advance(cancellationDuration)
        return { status: cancellationStatus }
      },
    },
    './automatic-cleanup': automatic,
    'server-only': {}, '../supabase/config': { getSupabasePublicConfig: () => ({ url: 'https://isolated.invalid' }) },
    './abandoned-draft-contract': contract,
    './abandoned-draft-executor': { executeAbandonedDraftCleanup: async () => assert.fail('Legacy finality executor must not run') },
    './abandoned-draft-eventual-retry': { executeEventualRetry: async () => { calls.push('eventual_executor'); return { status: 'idle', objects: 0 } } },
    './abandoned-draft-historical-cleanup': {}, './abandoned-draft-reconciliation': { parseReconciliationObservation: value => value?.reconciled === true ? value : null }, './abandoned-draft-storage-discovery': {},
    './abandoned-draft-versioned-storage': { versionedStorageRemoval: () => ({ available: async () => true }) },
    './file-retention-cleanup': {
      parseRetentionCoordination: () => true,
      executeFileRetentionCleanup: async (port, workSignal) => {
        if (cleanupStatus) return { status: cleanupStatus, objects: 0 }
        if (!recordAtDeadline) return { status: 'idle', objects: 0 }
        advance(25000)
        assert.equal(workSignal.aborted, true, 'Stop destructive work with time reserved for recording')
        assert.equal(await port.record({ claim_id: 'synthetic' }, 'uncertain', { physical_erasure: false }), true)
        assert.equal(recordSignal.aborted, false, 'Independent recorder retains its reserved capacity')
        advance(30000)
        assert.equal(recordSignal.aborted, true, 'Recorder cannot extend the total 30-second budget')
        return { status: 'review', objects: 1 }
      },
    },
    '../supabase/admin': { createAdminClient: fetcher => ({
      storage: { from: () => ({}) },
      rpc: name => ({
        abortSignal: async () => { calls.push(name); return { data: name === 'prepare_automatic_file_cleanup' ? category : name === 'coordinate_file_retention'
          ? { protocol: 1, state: 'observed', expired: 0, observed: 0 } : name === 'observe_abandoned_draft_reconciliation' ? { reconciled: true } : { protocol: 1, ready }, error: name === rpcError ? { message: 'synthetic real failure' } : null } },
        then: (resolve, reject) => fetcher('https://isolated.invalid/record', { method: 'POST' }).then(() => ({ data: true, error: null })).then(resolve, reject),
      }),
    }) },
  }, { process: { env }, AbortSignal: signalClock, fetch: async (_url, init) => { recordSignal = init.signal; return {} } })
  return { run: mod.runAbandonedDraftCoordinator, calls }
}

test('retention idle falls through to the authorized eventual executor', async () => {
  const f = server()
  assert.equal((await f.run()).status, 'idle')
  assert.ok(f.calls.includes('coordinate_file_retention'))
  assert.ok(f.calls.includes('eventual_executor'))
})
test('a durably recorded cancellation retry does not block other cleanup work', async () => {
  const f = server({ maintenance: true, cancellationStatus: 'reconciled' })
  assert.equal((await f.run()).status, 'idle')
  assert.ok(f.calls.includes('coordinate_file_retention'))
  assert.ok(f.calls.includes('eventual_executor'))
})
test('an unavailable cancellation result or exhausted work budget stops this pass', async () => {
  for (const [status, duration] of [['unavailable', 0], ['reconciled', 25000]]) {
    const f = server({ maintenance: true, cancellationStatus: status, cancellationDuration: duration })
    assert.equal((await f.run()).status, status)
    assert.deepEqual(f.calls, [])
  }
})
test('invalid production cleanup bounds are visible failures before any database work', async () => {
  const f = server({ invalidLimits: true }), result = await f.run()
  assert.equal(result.status, 'unavailable')
  assert.equal(result.failure_code, 'invalid_cleanup_limits')
  assert.equal(f.calls.length, 0)
})
test('uncertainty recording has reserved time but cannot exceed the overall invocation budget', async () => {
  assert.equal((await server({ recordAtDeadline: true }).run()).status, 'review')
})

// A ready legacy coordinator must not dispatch its disabled finality executor.
test('retention idle with legacy ready=true completes authorized maintenance without legacy dispatch', async () => {
  const f = server({ ready: true, maintenance: true })
  assert.equal((await f.run()).status, 'idle')
  assert.deepEqual(f.calls, ['prepare_automatic_file_cleanup', 'coordinate_file_retention', 'coordinate_abandoned_draft_cleanup', 'observe_abandoned_draft_reconciliation', 'eventual_executor'])
})
test('real retention, coordinator and reconciliation errors remain unavailable', async () => {
  for (const rpcError of ['prepare_automatic_file_cleanup', 'coordinate_file_retention', 'coordinate_abandoned_draft_cleanup', 'observe_abandoned_draft_reconciliation']) {
    const f = server({ ready: true, maintenance: true, rpcError })
    assert.equal((await f.run()).status, 'unavailable', rpcError)
    assert.equal(f.calls.filter(name => name === rpcError).length, 1, 'No immediate retry')
  }
})
test('retention review and unavailable results never become idle success', async () => {
  for (const cleanupStatus of ['review', 'unavailable']) {
    const f = server({ ready: true, cleanupStatus })
    assert.equal((await f.run()).status, cleanupStatus)
    assert.deepEqual(f.calls, ['prepare_automatic_file_cleanup', 'coordinate_file_retention', 'coordinate_abandoned_draft_cleanup'])
  }
})


test('missing or malformed automatic preparation fails closed before any executor', async () => {
  for (const category of [null, {}, 'unknown']) {
    const f = server({ category })
    assert.equal((await f.run()).failure_code, 'automatic_cleanup_contract_unavailable')
    assert.deepEqual(f.calls, ['prepare_automatic_file_cleanup'])
  }
})
