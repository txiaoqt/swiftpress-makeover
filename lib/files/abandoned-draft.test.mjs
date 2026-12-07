import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const require = createRequire(import.meta.url)
const ts = require('typescript')
function load(path, mocks = {}, env = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, require: (name) => {
    if (name === 'server-only') return {}
    assert.ok(Object.hasOwn(mocks, name), `Unexpected dependency ${name}`)
    return mocks[name]
  }, process: { env }, AbortSignal, performance, TextEncoder, TextDecoder, Request, Response, URL, Buffer, fetch })
  return exports
}
const core = load('./lifecycle-core.ts')
const identity = load('./draft-object-identity.ts')
const contract = load('./abandoned-draft-contract.ts', { './lifecycle-core': core, './draft-object-identity': identity })
const executor = load('./abandoned-draft-executor.ts', { './abandoned-draft-contract': contract })
const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
const clone = (value) => JSON.parse(JSON.stringify(value))
function fixture() {
  return { protocol: 1, execution_id: id(1), claims: [{
    file_id: id(2), submission_id: id(3), order_id: null,
    customer_id: id(5), guest_session_id: null, file_sequence: 1,
    claim_id: id(6), manifest_digest: 'a'.repeat(64),
    database_now: '2026-10-16T02:00:00Z', lease_until: '2026-10-16T02:05:00Z',
    due_at: '2026-10-16T01:00:00Z', reason: 'terminal', cohort: 'new',
    historical_approval_digest: null, writer_fence: 'closed', protection_check: 'clear',
    objects: [{ bucket: 'order-files', path: `registered/${id(5)}/${id(3)}/1`,
      object_id: id(7), storage_version: 'synthetic-version', evidence_id: id(2), roles: ['original', 'canonical'] }],
  }] }
}
function setup({ batch = fixture(), ready = true, error = null, preparationError = null, recheck, removeError = null,
  absence = { status: 404, statusCode: 'NoSuchKey' }, finalizes = true, retryError = null,
  mockVerifier = true, reconciliationError = null, reconciliationData,
  env = { SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'true' } } = {}) {
  const calls = []
  for (const claim of batch.claims) for (const object of claim.objects) {
    if (!Object.hasOwn(object, 'storage_version')) object.storage_version = 'synthetic-version'
  }
  const server = load('./abandoned-draft-server.ts', {
    '../order/unsubmitted-cancellation-server': { reconcileCustomerOrderCancellation: async () => ({ status: 'idle' }) },
    './automatic-cleanup': load('./automatic-cleanup.ts'),
    './abandoned-draft-eventual-retry': {
      executeEventualRetry: async () => { throw new Error('Unexpected disabled eventual retry') },
    },
    './file-retention-cleanup': {
      executeFileRetentionCleanup: async () => { throw new Error('Unexpected disabled retention cleanup') },
      parseRetentionCoordination: () => { throw new Error('Unexpected disabled retention maintenance') },
    },
    '../supabase/config': { getSupabasePublicConfig: () => ({ url: 'https://storage.example.invalid' }) },
    './abandoned-draft-versioned-storage': load('./abandoned-draft-versioned-storage.ts'),
    './lifecycle-core': core,
    // Existing transport cases model a future independent verifier, entirely
    // in this test process. They are NOT physical-finality evidence. Production
    // wiring is tested separately with mockVerifier=false and remains blocked.
    './abandoned-draft-executor': { executeAbandonedDraftCleanup: (port, limits) => executor.executeAbandonedDraftCleanup(
      mockVerifier ? { ...port, verificationAvailable: async () => true, absent: async (path) => {
        calls.push(['verify_absence', path])
        const result = typeof absence === 'function' ? absence(path) : absence
        return result?.status === 404 && result.statusCode === 'NoSuchKey'
      } } : port, limits) },
    './abandoned-draft-contract': contract,
    './abandoned-draft-storage-discovery': { discoverStorageBucket: async () => { throw new Error('Unexpected disabled discovery') } },
    './abandoned-draft-historical-cleanup': { executeHistoricalCleanup: async () => { throw new Error('Unexpected disabled historical cleanup') } },
    './abandoned-draft-eventual-cleanup': { executeEventualCleanup: async () => { throw new Error('Unexpected disabled eventual cleanup') } },
    './abandoned-draft-reconciliation': load('./abandoned-draft-reconciliation.ts'),
    '../supabase/admin': { createAdminClient: () => {
      calls.push(['client'])
      return {
        rpc: (name, args) => ({ abortSignal: async (signal) => {
          assert.ok(signal instanceof AbortSignal)
          calls.push([name, args])
          if (name === 'prepare_automatic_file_cleanup') return { data: preparationError ? null : 'eventual', error: preparationError }
          if (name === 'observe_abandoned_draft_reconciliation') return { data: reconciliationData ?? { protocol: 1, authorizes_deletion: false, physical_absence: 'unverified', seeded: 0, observed: 0, present: 0, absent: 0, reappeared: 0, review: 0 }, error: reconciliationError }
          if (name === 'coordinate_abandoned_draft_cleanup') return { data: { protocol: 1, ready }, error }
          if (name === 'claim_abandoned_draft_file_cleanup') return { data: clone(batch), error: null }
          if (name === 'recheck_abandoned_draft_file_cleanup') return { data: recheck ? recheck(clone(batch)) : clone(batch), error: null }
          if (name === 'finalize_abandoned_draft_file_cleanup') return { data: finalizes, error: null }
          if (name === 'retry_abandoned_draft_file_cleanup') return { data: true, error: retryError }
          throw new Error(`Unexpected RPC ${name}`)
        } }),
        storage: { from: (bucket) => {
          assert.equal(bucket, 'order-files')
          return {
            remove: async (paths) => { calls.push(['remove', paths]); return { error: removeError } },
            info: async (path) => { calls.push(['info', path]); return { error: typeof absence === 'function' ? absence(path) : absence } },
          }
        } },
      }
    } },
  }, env)
  return { calls, run: server.runAbandonedDraftCoordinator }
}

test('disabled coordinator creates no client or external operation', async () => {
  const flow = setup({ env: {} })
  assert.equal((await flow.run()).status, 'disabled')
  assert.deepEqual(flow.calls, [])
})

test('maintenance-only activation cannot claim or delete even if database says ready', async () => {
  const flow = setup({ ready: true, env: { SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED: 'true' } })
  const result = await flow.run()
  assert.equal(result.status, 'idle')
  assert.equal(result.reconciliation.observed, 0)
  assert.equal(result.reconciliation.review, 0)
  assert.deepEqual(flow.calls.map((call) => call[0]), ['client', 'prepare_automatic_file_cleanup', 'coordinate_abandoned_draft_cleanup', 'observe_abandoned_draft_reconciliation'])
})

for (const options of [{ reconciliationError: { code: 'PGRST202' } },
  { reconciliationError: { code: '42501' } }, { reconciliationData: { protocol: 1, authorizes_deletion: true } }]) {
  test(`missing, denied or unsafe reconciliation cannot reach cleanup: ${JSON.stringify(options)}`, async () => {
    const flow = setup({ ...options, env: { SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED: 'true',
      SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'true' } })
    assert.equal((await flow.run()).status, 'unavailable')
    assert.deepEqual(flow.calls.map((call) => call[0]), ['client', 'prepare_automatic_file_cleanup', 'coordinate_abandoned_draft_cleanup', 'observe_abandoned_draft_reconciliation'])
  })
}

for (const absence of [{ status: 404, statusCode: 'NoSuchKey' },
  { status: 404, statusCode: '404', message: 'Object not found' }, null]) {
  test(`production verifier absence blocks claims/deletion despite catalog response ${JSON.stringify(absence)}`, async () => {
    const flow = setup({ mockVerifier: false, absence, finalizes: true })
    assert.equal((await flow.run()).status, 'unavailable')
    assert.deepEqual(flow.calls.map(([name]) => name), ['client', 'prepare_automatic_file_cleanup', 'coordinate_abandoned_draft_cleanup'])
  })
}

test('a changed object version cannot reuse the same manifest authority', async () => {
  const flow = setup({ recheck: (batch) => { batch.claims[0].objects[0].storage_version = 'different-version'; return batch } })
  assert.equal((await flow.run()).status, 'retryable')
  assert.equal(flow.calls.some(([name]) => name === 'remove' || name === 'finalize_abandoned_draft_file_cleanup'), false)
})

test('missing version at recheck cannot silently downgrade the evidence contract', async () => {
  const flow = setup({ recheck: (batch) => { delete batch.claims[0].objects[0].storage_version; return batch } })
  assert.equal((await flow.run()).status, 'retryable')
  assert.equal(flow.calls.some(([name]) => name === 'remove'), false)
})

for (const error of [{ code: 'PGRST202' }, { code: '42883' }, { code: '42501' }, { code: '57014' }]) {
  test(`coordinator failure ${error.code} cannot reach claim or Storage`, async () => {
    const flow = setup({ error })
    assert.equal((await flow.run()).status, 'unavailable')
    assert.equal(flow.calls.length, 3)
  })
}

test('empty coordination stops before claim and Storage', async () => {
  const flow = setup({ ready: false })
  assert.equal((await flow.run()).status, 'idle')
  assert.equal(flow.calls.length, 3)
})

for (const [name, mutate] of [
  ['completed', (b) => { b.claims[0].reason = 'completed'; b.claims[0].order_id = id(4) }],
  ['historical', (b) => { b.claims[0].cohort = 'historical'; b.claims[0].historical_approval_digest = 'a'.repeat(64) }],
  ['open writer', (b) => { b.claims[0].writer_fence = 'open' }],
  ['payment protection', (b) => { b.claims[0].protection_check = 'payment_pending' }],
  ['unknown per-attempt namespace', (b) => { b.claims[0].objects[0].path += `/${id(20)}` }],
  ['foreign customer', (b) => { b.claims[0].customer_id = id(21) }],
]) {
  test(`${name} claim is rejected before physical operations`, async () => {
    const batch = fixture()
    mutate(batch)
    const flow = setup({ batch })
    assert.equal((await flow.run()).status, 'unavailable')
    assert.equal(flow.calls.some(([name]) => name === 'remove' || name === 'info'), false)
  })
}

test('mocked exact Registered manifest is rechecked, removed and finalized in order', async () => {
  const flow = setup()
  assert.equal((await flow.run()).status, 'finalized')
  assert.deepEqual(flow.calls.map(([name]) => name), ['client', 'prepare_automatic_file_cleanup', 'coordinate_abandoned_draft_cleanup',
    'claim_abandoned_draft_file_cleanup', 'recheck_abandoned_draft_file_cleanup', 'remove', 'verify_absence',
    'finalize_abandoned_draft_file_cleanup'])
  assert.deepEqual(Array.from(flow.calls.find(([name]) => name === 'remove')[1]), [fixture().claims[0].objects[0].path])
  const claim = flow.calls.find(([name]) => name === 'claim_abandoned_draft_file_cleanup')[1]
  assert.equal(claim.p_file_limit, 10)
  assert.equal(claim.p_object_limit, 20)
  assert.equal(claim.p_max_attempts, 3)
})

test('mocked Walk-in manifest stays in its exact session namespace', async () => {
  const batch = fixture()
  batch.claims[0].customer_id = null
  batch.claims[0].guest_session_id = id(9)
  batch.claims[0].objects[0].path = `walk-in/${id(9)}/${id(3)}/1`
  assert.equal((await setup({ batch }).run()).status, 'finalized')
})

test('managed original and preview use their exact durable evidence suffixes', async () => {
  const batch = fixture()
  batch.claims[0].objects[0].evidence_id = id(30)
  batch.claims[0].objects[0].path += `/${id(30)}`
  const preview = `validation-previews/registered/${id(3)}/${id(2)}/${id(31)}.pdf`
  batch.claims[0].objects.push({ bucket: 'order-files', path: preview,
    object_id: id(32), evidence_id: id(31), roles: ['preview'] })
  const flow = setup({ batch })
  assert.equal((await flow.run()).status, 'finalized')
  assert.deepEqual(Array.from(flow.calls.find(([name]) => name === 'remove')[1]),
    [batch.claims[0].objects[0].path, preview])
})

test('recheck cannot substitute another managed attempt under the same logical path', async () => {
  const batch = fixture()
  batch.claims[0].objects[0].evidence_id = id(30)
  batch.claims[0].objects[0].path += `/${id(30)}`
  const flow = setup({ batch, recheck: (b) => {
    b.claims[0].objects[0].evidence_id = id(31)
    b.claims[0].objects[0].path = b.claims[0].objects[0].path.replace(id(30), id(31))
    return b
  } })
  assert.equal((await flow.run()).status, 'retryable')
  assert.equal(flow.calls.some(([name]) => name === 'remove'), false)
})

test('exact unused-preview manifest never authorizes deleting its registered original', async () => {
  const batch = fixture()
  batch.claims[0].resource_kind = 'orphan_preview'
  const path = `validation-previews/registered/${id(3)}/${id(2)}/${id(31)}.pdf`
  batch.claims[0].objects = [{ bucket: 'order-files', path, object_id: id(32), evidence_id: id(31), roles: ['preview'] }]
  const flow = setup({ batch })
  assert.equal((await flow.run()).status, 'finalized')
  assert.deepEqual(Array.from(flow.calls.find(([name]) => name === 'remove')[1]), [path])
})

test('unregistered original retains a distinct durable attempt identity', async () => {
  const batch = fixture()
  batch.claims[0].resource_kind = 'orphan_original'
  batch.claims[0].file_id = id(30)
  batch.claims[0].objects[0].evidence_id = id(30)
  batch.claims[0].objects[0].path += `/${id(30)}`
  batch.claims[0].objects[0].roles = ['original']
  assert.equal((await setup({ batch }).run()).status, 'finalized')
})

test('orphan classification cannot launder a legacy or foreign preview path', async () => {
  for (const path of [`validation-previews/registered/${id(3)}/${id(2)}.pdf`,
    `validation-previews/registered/${id(40)}/${id(2)}/${id(31)}.pdf`]) {
    const batch = fixture()
    batch.claims[0].resource_kind = 'orphan_preview'
    batch.claims[0].objects = [{ bucket: 'order-files', path, object_id: id(32), evidence_id: id(31), roles: ['preview'] }]
    const flow = setup({ batch })
    assert.equal((await flow.run()).status, 'unavailable')
    assert.equal(flow.calls.some(([name]) => name === 'remove'), false)
  }
})

test('changed identity at recheck prevents Storage access and requests durable retry', async () => {
  const flow = setup({ recheck: (b) => { b.claims[0].objects[0].object_id = id(90); return b } })
  assert.equal((await flow.run()).status, 'retryable')
  assert.equal(flow.calls.some(([name]) => name === 'remove' || name === 'info'), false)
  assert.equal(flow.calls.at(-1)[0], 'retry_abandoned_draft_file_cleanup')
})

test('missing-at-claim object is never sent to remove', async () => {
  const batch = fixture()
  batch.claims[0].objects[0].object_id = null
  const flow = setup({ batch })
  assert.equal((await flow.run()).status, 'finalized')
  assert.equal(flow.calls.some(([name]) => name === 'remove'), false)
})

for (const options of [{ removeError: { status: 503 } },
  { absence: { status: 404, statusCode: 'AccessDenied' } },
  { absence: { status: 403, statusCode: 'NoSuchKey' } }, { absence: null }, { finalizes: false }]) {
  test(`ambiguous deletion ${JSON.stringify(options)} stays retryable`, async () => {
    const flow = setup(options)
    assert.equal((await flow.run()).status, 'retryable')
    assert.equal(flow.calls.at(-1)[0], 'retry_abandoned_draft_file_cleanup')
  })
}

test('retry-registration failure retains lease recovery instead of claiming success', async () => {
  const flow = setup({ removeError: { status: 503 }, retryError: { code: '57014' } })
  assert.equal((await flow.run()).retry_registration, 'lease_recovery_required')
})

test('mock verifier must cover each exact original and preview before mocked finalization', async () => {
  const batch = fixture()
  const preview = `validation-previews/registered/${id(3)}/${id(2)}.pdf`
  batch.claims[0].objects.push({ bucket: 'order-files', path: preview,
    object_id: id(26), evidence_id: id(27), roles: ['preview'] })
  const flow = setup({ batch })
  assert.equal((await flow.run()).status, 'finalized')
  assert.deepEqual(Array.from(flow.calls.find(([name]) => name === 'remove')[1]),
    [batch.claims[0].objects[0].path, preview])
  assert.deepEqual(flow.calls.filter(([name]) => name === 'verify_absence').map((call) => call[1]),
    [batch.claims[0].objects[0].path, preview])
})

test('partial deletion or uncertain preview absence cannot finalize either object', async () => {
  const batch = fixture()
  const preview = `validation-previews/registered/${id(3)}/${id(2)}.pdf`
  batch.claims[0].objects.push({ bucket: 'order-files', path: preview,
    object_id: id(26), evidence_id: id(27), roles: ['preview'] })
  const flow = setup({ batch, absence: (path) => path === preview
    ? { status: 503, statusCode: 'Unavailable' } : { status: 404, statusCode: 'NoSuchKey' } })
  assert.equal((await flow.run()).status, 'retryable')
  assert.equal(flow.calls.some(([name]) => name === 'finalize_abandoned_draft_file_cleanup'), false)
  assert.equal(flow.calls.at(-1)[0], 'retry_abandoned_draft_file_cleanup')
})

test('configuration permits only lowering execution limits', async () => {
  const limits = contract.readAbandonedDraftLimits({ SWIFTPRESS_ABANDONED_DRAFT_FILE_LIMIT: '1',
    SWIFTPRESS_ABANDONED_DRAFT_OBJECT_LIMIT: '2', SWIFTPRESS_ABANDONED_DRAFT_DURATION_MS: '10000' })
  assert.equal(limits.files, 1)
  assert.equal(limits.objects, 2)
  for (const invalid of ['0', '-1', '11', '1.5', ' 1', 'NaN']) {
    const flow = setup({ env: { SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'true',
      SWIFTPRESS_ABANDONED_DRAFT_FILE_LIMIT: invalid } })
    assert.equal((await flow.run()).status, 'unavailable')
    assert.deepEqual(flow.calls, [])
  }
})

test('lower configured file and object bounds reject oversized database batches', async () => {
  const twoFiles = fixture()
  const second = clone(twoFiles.claims[0])
  second.file_id = id(22)
  second.submission_id = id(23)
  second.claim_id = id(24)
  second.objects[0].path = `registered/${id(5)}/${id(23)}/1`
  second.objects[0].object_id = id(25)
  second.objects[0].evidence_id = id(22)
  twoFiles.claims.push(second)
  const twoObjects = fixture()
  twoObjects.claims[0].objects.push({ bucket: 'order-files',
    path: `validation-previews/registered/${id(3)}/${id(2)}.pdf`,
    object_id: id(26), evidence_id: id(2), roles: ['preview'] })
  for (const [batch, limit] of [[twoFiles, { SWIFTPRESS_ABANDONED_DRAFT_FILE_LIMIT: '1' }],
    [twoObjects, { SWIFTPRESS_ABANDONED_DRAFT_OBJECT_LIMIT: '1' }]]) {
    const flow = setup({ batch, env: { SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'true', ...limit } })
    assert.equal((await flow.run()).status, 'unavailable')
    assert.equal(flow.calls.some(([name]) => name === 'remove' || name === 'info'), false)
  }
})

test('coordination response requires the exact versioned shape', () => {
  for (const value of [null, {}, { protocol: 1, ready: true, paths: [] }, { protocol: 2, ready: false },
    { protocol: 1, ready: 'true' }]) assert.equal(contract.parseAbandonedDraftCoordination(value), null)
})

test('endpoint requires explicit activation and authenticates before execution', async () => {
  let calls = 0
  const mocks = { 'node:crypto': require('node:crypto'),
    '../../../../lib/files/abandoned-draft-server': { runAbandonedDraftCoordinator: async () => {
      calls++
      return { status: 'idle', files: 0, objects: 0 }
    } } }
  const path = '../../app/api/internal/abandoned-drafts/route.ts'
  const url = 'http://localhost.invalid/api/internal/abandoned-drafts'
  assert.equal((await load(path, mocks).POST(new Request(url, { method: 'POST' }))).status, 404)
  const secret = 'synthetic-coordinator-secret-'.repeat(2)
  const route = load(path, mocks, { SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED: 'true',
    SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_SECRET: secret })
  assert.equal((await route.POST(new Request(url, { method: 'POST' }))).status, 401)
  assert.equal(calls, 0)
  const headers = { authorization: `Bearer ${secret}` }
  for (const body of [undefined, '{}']) {
    const response = await route.POST(new Request(url, { method: 'POST', headers, body }))
    assert.equal(response.status, 200)
    assert.equal(response.headers.get('Cache-Control'), 'no-store')
  }
  for (const request of [new Request(`${url}?path=foreign`, { method: 'POST', headers }),
    new Request(url, { method: 'POST', headers, body: '{"paths":[]}' })]) {
    assert.equal((await route.POST(request)).status, 400)
  }
  assert.equal(calls, 2)
})


test('automatic cleanup preparation failure stops before coordination or any Storage operation', async () => {
 const flow = setup({ preparationError: { code: '57014' } })
 assert.equal((await flow.run()).status, 'unavailable')
 assert.deepEqual(flow.calls.map(([name]) => name), ['client', 'prepare_automatic_file_cleanup'])
})
