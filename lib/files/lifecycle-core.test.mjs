import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
const exports = {}
vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./lifecycle-core.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText, { exports, performance, AbortSignal, TextEncoder, URL, Map, Set, Date })
const { executeFileCleanup, parseCleanupBatch, CLEANUP_LIMITS } = exports
const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
const clone = (value) => JSON.parse(JSON.stringify(value))
function fixture() {
  return { protocol: 1, execution_id: id(1), claims: [{
    file_id: id(2), submission_id: id(3), order_id: id(4), customer_id: id(5), guest_session_id: null,
    file_sequence: 1, claim_id: id(6), manifest_digest: 'a'.repeat(64), database_now: '2026-10-16T02:00:00Z',
    lease_until: '2026-10-16T02:02:00Z', due_at: '2026-10-16T02:00:00Z', reason: 'completed',
    cohort: 'new', historical_approval_digest: null, writer_fence: 'closed', protection_check: 'clear',
    objects: [{ bucket: 'order-files', path: `registered/${id(5)}/${id(3)}/1`, object_id: id(7),
      evidence_id: id(2), roles: ['original', 'canonical'] }],
  }] }
}
function setup(batch = fixture(), overrides = {}) {
  const calls = []
  const port = {
    claim: async (mode) => { calls.push(['claim', mode]); return clone(batch) },
    recheck: async () => { calls.push(['recheck']); return clone(batch) },
    remove: async (paths) => { calls.push(['remove', [...paths]]); return true },
    absent: async (path) => { calls.push(['absent', path]); return true },
    finalize: async () => { calls.push(['finalize']); return true },
    retry: async () => { calls.push(['retry']) },
    ...overrides,
  }
  return { calls, run: (mode = 'due') => executeFileCleanup(port, mode) }
}

test('deletes exact deduplicated original/canonical references, confirms absence, then finalizes', async () => {
  const batch = fixture()
  batch.claims[0].objects.push(clone(batch.claims[0].objects[0]))
  const flow = setup(batch)
  assert.equal((await flow.run()).status, 'finalized')
  assert.deepEqual(flow.calls.map((call) => call[0]), ['claim', 'recheck', 'remove', 'absent', 'finalize'])
  assert.equal(flow.calls[2][1].length, 1)
})

test('original, DOCX canonical/preview and recorded Tarpaulin revisions are enumerated once', async () => {
  const batch = fixture(), claim = batch.claims[0]
  claim.objects.push({ bucket: 'order-files', path: `validation-previews/registered/${id(3)}/${id(2)}.pdf`,
    object_id: id(8), evidence_id: id(2), roles: ['preview', 'canonical'] })
  claim.objects.push({ bucket: 'order-files', path: `tarpaulin-revisions/${id(4)}/revision.pdf`,
    object_id: id(9), evidence_id: id(10), roles: ['revision'] })
  const flow = setup(batch)
  assert.equal((await flow.run()).objects, 3)
  assert.equal(flow.calls.find((call) => call[0] === 'remove')[1].length, 3)
})

test('Walk-in identities use session-bound paths and terminal work cannot name an order', async () => {
  const batch = fixture(), claim = batch.claims[0]
  claim.customer_id = null; claim.guest_session_id = id(11); claim.order_id = null; claim.reason = 'terminal'
  claim.objects[0].path = `walk-in/${id(11)}/${id(3)}/1`
  assert.equal((await setup(batch).run('event')).status, 'finalized')
  claim.order_id = id(4)
  assert.equal((await setup(batch).run()).status, 'unavailable')
})

for (const [name, mutate] of [
  ['wrong bucket', (b) => { b.claims[0].objects[0].bucket = 'public' }],
  ['foreign original', (b) => { b.claims[0].objects[0].path = `registered/${id(99)}/${id(3)}/1` }],
  ['foreign preview', (b) => { b.claims[0].objects[0].path = `validation-previews/registered/${id(99)}/${id(2)}.pdf` }],
  ['unfenced validator', (b) => { b.claims[0].writer_fence = 'open' }],
  ['financial protection', (b) => { b.claims[0].protection_check = 'payment_pending' }],
  ['not due', (b) => { b.claims[0].due_at = '2026-10-16T02:00:01Z' }],
  ['lease too short', (b) => { b.claims[0].lease_until = '2026-10-16T02:00:59Z' }],
  ['historical without approval', (b) => { b.claims[0].cohort = 'historical' }],
  ['historical inventory changed', (b) => { b.claims[0].cohort = 'historical'; b.claims[0].historical_approval_digest = 'b'.repeat(64) }],
  ['duplicate file', (b) => { b.claims.push(clone(b.claims[0])) }],
  ['cross-file object reuse', (b) => { const c = clone(b.claims[0]); c.file_id = id(12); b.claims.push(c) }],
  ['identity changed within aliases', (b) => { const o = clone(b.claims[0].objects[0]); o.object_id = id(12); b.claims[0].objects.push(o) }],
  ['path traversal', (b) => { b.claims[0].objects[0].path += '/../file' }],
  ['unreviewed payload', (b) => { b.claims[0].extra = 'unexpected' }],
  ['missing original', (b) => { b.claims[0].objects[0].roles = ['canonical'] }],
]) {
  test(`fails closed before Storage: ${name}`, async () => {
    const batch = fixture(); mutate(batch)
    const flow = setup(batch)
    assert.equal((await flow.run()).status, 'unavailable')
    assert.deepEqual(flow.calls.map((call) => call[0]), ['claim'])
  })
}

test('historical exact approved digest is mandatory for every dispatch mode', async () => {
  for (const mode of ['event', 'due', 'recovery']) {
    const batch = fixture(); batch.claims[0].cohort = 'historical'
    const flow = setup(batch)
    assert.equal((await flow.run(mode)).status, 'unavailable')
    batch.claims[0].historical_approval_digest = batch.claims[0].manifest_digest
    assert.equal((await setup(batch).run(mode)).status, 'finalized')
  }
})

test('recheck cannot silently replace approval, token, identity or owner', async () => {
  for (const change of [(b) => { b.claims[0].claim_id = id(99) }, (b) => { b.claims[0].manifest_digest = 'b'.repeat(64) },
    (b) => { b.claims[0].objects[0].object_id = id(99) }]) {
    const changed = fixture(); change(changed)
    const flow = setup(fixture(), { recheck: async () => changed })
    assert.equal((await flow.run()).status, 'retryable')
    assert.equal(flow.calls.some((call) => call[0] === 'remove'), false)
    assert.equal(flow.calls.at(-1)[0], 'retry')
  }
})

test('already absent objects are only checked, never sent to remove', async () => {
  const batch = fixture(); batch.claims[0].objects[0].object_id = null
  const flow = setup(batch)
  assert.equal((await flow.run()).status, 'finalized')
  assert.deepEqual(flow.calls.map((call) => call[0]), ['claim', 'recheck', 'absent', 'finalize'])
})

test('partial failure, missing absence proof and failed acknowledgement retain retryability', async () => {
  for (const overrides of [{ remove: async () => false }, { absent: async () => false },
    { absent: async () => { throw new Error('timeout') } }, { finalize: async () => false }]) {
    const flow = setup(fixture(), overrides)
    assert.equal((await flow.run()).status, 'retryable')
    assert.equal(flow.calls.at(-1)[0], 'retry')
  }
})

test('a retry after physical success and lost finalization verifies absence again', async () => {
  const batch = fixture(), first = setup(batch, { finalize: async () => false })
  assert.equal((await first.run()).status, 'retryable')
  batch.claims[0].claim_id = id(99); batch.claims[0].objects[0].object_id = null
  assert.equal((await setup(batch).run('recovery')).status, 'finalized')
})

test('empty queue and database-deduplicated delivery do no Storage work or acknowledgement writes', async () => {
  const batch = fixture(); batch.claims = []
  for (const mode of ['due', 'event', 'recovery']) {
    const flow = setup(batch)
    assert.equal((await flow.run(mode)).status, 'idle')
    assert.deepEqual(flow.calls, [['claim', mode]])
  }
})

test('file count and object count have independent hard bounds', async () => {
  const batch = fixture()
  batch.claims = Array.from({ length: CLEANUP_LIMITS.files + 1 }, () => clone(batch.claims[0]))
  assert.equal(parseCleanupBatch(batch), null)
  const objects = fixture()
  objects.claims[0].objects = Array.from({ length: CLEANUP_LIMITS.objects + 1 }, () => clone(objects.claims[0].objects[0]))
  assert.equal(parseCleanupBatch(objects), null)
})

test('database failure and retry-registration failure are bounded and do not invent success', async () => {
  const flow = setup(fixture(), { remove: async () => { throw new Error('network') }, retry: async () => { throw new Error('network') } })
  assert.equal((await flow.run()).status, 'retryable')
  assert.equal(flow.calls.filter((call) => call[0] === 'claim').length, 1)
  assert.equal((await setup(null).run()).status, 'unavailable')
})


test('fresh recheck renews authority and the refreshed batch reaches finalization', async () => {
  const refreshed = fixture()
  refreshed.claims[0].database_now = '2026-10-16T02:01:00Z'
  refreshed.claims[0].lease_until = '2026-10-16T02:03:00Z'
  let finalized
  const flow = setup(fixture(), { recheck: async () => refreshed, finalize: async (batch) => { finalized = batch; return true } })
  assert.equal((await flow.run()).status, 'finalized')
  assert.equal(finalized.claims[0].database_now, refreshed.claims[0].database_now)
  assert.equal(finalized.claims[0].lease_until, refreshed.claims[0].lease_until)
})

for (const [name, mutate] of [
  ['backwards database time', (c) => { c.database_now = '2026-10-16T01:59:59Z' }],
  ['expired renewed lease', (c) => { c.database_now = '2026-10-16T02:02:01Z' }],
  ['reopened fence', (c) => { c.writer_fence = 'open' }],
  ['new financial protection', (c) => { c.protection_check = 'pending' }],
]) test(`fresh recheck rejects ${name} before Storage`, async () => {
  const changed = fixture(); mutate(changed.claims[0])
  const flow = setup(fixture(), { recheck: async () => changed })
  assert.equal((await flow.run()).status, 'retryable')
  assert.equal(flow.calls.some(([name]) => name === 'remove'), false)
})

test('lost retry registration reports durable lease recovery without another claim', async () => {
  const flow = setup(fixture(), { remove: async () => false, retry: async () => { throw new Error('private transport') } })
  const result = await flow.run()
  assert.equal(result.retry_registration, 'lease_recovery_required')
  assert.doesNotMatch(JSON.stringify(result), /private transport/)
  assert.equal(flow.calls.filter(([name]) => name === 'claim').length, 1)
})
