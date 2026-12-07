import assert from 'node:assert/strict'
import test from 'node:test'
import fs from 'node:fs'
import vm from 'node:vm'
import { createRequire } from 'node:module'
const ts = createRequire(import.meta.url)('typescript')
function load(name, deps = {}, globals = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(new URL('../../../lib/files/' + name, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, AbortSignal, TextEncoder, URL, Date,
    require: key => { assert.ok(Object.hasOwn(deps, key), key); return deps[key] }, ...globals })
  return exports
}
const core = load('lifecycle-core.ts'), identity = load('draft-object-identity.ts')
const contract = load('abandoned-draft-contract.ts', { './lifecycle-core': core, './draft-object-identity': identity })
function coordinator(env) {
  const calls = [], forbidden = () => assert.fail('Disabled deletion reached a destructive port')
  const server = load('abandoned-draft-server.ts', {
    '../order/unsubmitted-cancellation-server': { reconcileCustomerOrderCancellation: async () => ({ status: 'idle' }) },
    'server-only': {}, '../supabase/config': { getSupabasePublicConfig: forbidden },
    './automatic-cleanup': { oneObjectRemoval: () => forbidden, runAutomaticCleanup: forbidden },
    './abandoned-draft-contract': contract,
    './abandoned-draft-executor': { executeAbandonedDraftCleanup: forbidden },
    './abandoned-draft-eventual-retry': { executeEventualRetry: forbidden },
    './abandoned-draft-historical-cleanup': { executeHistoricalCleanup: forbidden },
    './abandoned-draft-versioned-storage': { versionedStorageRemoval: forbidden },
    './abandoned-draft-reconciliation': { parseReconciliationObservation: x => x },
    './file-retention-cleanup': { executeFileRetentionCleanup: forbidden, parseRetentionCoordination: x => x },
    '../supabase/admin': { createAdminClient: () => {
      calls.push('client')
      return { storage: { from: forbidden }, rpc: name => ({ abortSignal: async () => {
        calls.push(name)
        assert.ok(['prepare_automatic_file_cleanup', 'coordinate_file_retention', 'coordinate_abandoned_draft_cleanup', 'observe_abandoned_draft_reconciliation'].includes(name), name)
        return { error: null, data: name === 'prepare_automatic_file_cleanup' ? 'retention'
          : name === 'coordinate_abandoned_draft_cleanup' ? { protocol: 1, ready: true } : { observed: 0 } }
      } }) }
    } },
  }, { process: { env: { NODE_ENV: 'production', ...env } }, fetch: forbidden })
  return { run: server.runAbandonedDraftCoordinator, calls }
}
test('cleanup disabled preserves deadline/retention maintenance even when database reports deletion ready', async () => {
  const f = coordinator({ SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'false', SWIFTPRESS_FILE_RETENTION_MAINTENANCE_ENABLED: 'true', SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED: 'true' })
  assert.equal((await f.run()).status, 'idle')
  assert.deepEqual(f.calls, ['client', 'prepare_automatic_file_cleanup', 'coordinate_file_retention', 'coordinate_abandoned_draft_cleanup', 'observe_abandoned_draft_reconciliation'])
})
test('subordinate cleanup switches cannot override the disabled master gate', async () => {
  for (const retention of ['false', 'true']) for (const eventual of ['false', 'true']) for (const historical of ['false', 'true']) {
    const f = coordinator({ SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'false', SWIFTPRESS_FILE_RETENTION_MAINTENANCE_ENABLED: 'true', SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED: 'true', SWIFTPRESS_FILE_RETENTION_CLEANUP_ENABLED: retention, SWIFTPRESS_ABANDONED_DRAFT_EVENTUAL_CLEANUP_ENABLED: eventual, SWIFTPRESS_HISTORICAL_QA_CLEANUP_ENABLED: historical })
    assert.equal((await f.run()).status, 'idle')
  }
})
test('retention-only maintenance remains available without abandoned deletion work', async () => {
  const f = coordinator({ SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'false', SWIFTPRESS_FILE_RETENTION_MAINTENANCE_ENABLED: 'true' })
  assert.equal((await f.run()).status, 'idle')
  assert.deepEqual(f.calls, ['client', 'prepare_automatic_file_cleanup', 'coordinate_file_retention'])
})
test('full maintenance freeze creates no client or external request', async () => {
  const f = coordinator({ SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'false' })
  assert.equal((await f.run()).status, 'disabled')
  assert.deepEqual(f.calls, [])
})
