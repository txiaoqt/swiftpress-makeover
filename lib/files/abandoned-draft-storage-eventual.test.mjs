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
  }).outputText, { exports, require: name => { if (!dependencies[name]) throw Error('Unexpected import'); return dependencies[name] } })
  return exports
}
const discovery = load('./abandoned-draft-storage-discovery.ts')
const cleanup = load('./abandoned-draft-eventual-cleanup.ts', { './abandoned-draft-storage-discovery': discovery })
const id = '11111111-1111-4111-8111-111111111111'
const path = `registered/customer/draft/1/${id}`
const object = { name: path, id }
const identity = { id, version: 'version-1', name: path, bucketId: 'order-files', size: 12 }
const signal = () => new AbortController().signal
function fixture(pages = [{ objects: [object], folders: [], hasNext: false }]) {
  const commits = [], options = [], failures = []
  let cursor = null, upper = null, index = 0
  const port = {
    claim: async () => ({ state: 'inventory', run_id: id, lease_id: id, cursor, upper_path: upper }),
    list: async o => {
      options.push(o)
      return { data: o.sortBy.order === 'desc' ? { objects: [pages.at(-1).objects.at(-1)], folders: [], hasNext: false } : pages[index], error: null }
    },
    info: async p => ({ data: { ...identity, name: p }, error: null }),
    commit: async (lease, objects, next, high) => { commits.push({ lease, objects, next, high }); cursor = next; upper = high; index++; return true },
    fail: async lease => { failures.push(lease) },
  }
  return { port, commits, options, failures }
}
test('flat bucket listing discovers deeply nested keys and preserves opaque pagination', async () => {
  const nested = { name: 'validation-previews/registered/draft/file/attempt.pdf', id }
  const f = fixture([{ objects: [object], folders: [], hasNext: true, nextCursor: 'opaque-token' }, { objects: [nested], folders: [], hasNext: false }])
  const r = await discovery.discoverStorageBucket(f.port, signal())
  assert.equal(r.observed, 2); assert.equal(f.commits.length, 2)
  assert.equal(f.options[2].cursor, 'opaque-token')
  assert.equal(f.commits[1].objects[0].path, nested.name)
  assert.ok(f.options.every(o => o.with_delimiter === false))
})
test('empty private bucket commits a complete empty page', async () => {
  const f = fixture(); f.port.list = async () => ({ data: { objects: [], folders: [], hasNext: false }, error: null })
  const r = await discovery.discoverStorageBucket(f.port, signal())
  assert.equal(r.observed, 0); assert.equal(f.commits[0].next, null)
})
test('partial info failure preserves cursor and does not retry the page', async () => {
  const f = fixture(); let calls = 0
  f.port.info = async () => { calls++; return { data: null, error: Error('transport') } }
  await assert.rejects(discovery.discoverStorageBucket(f.port, signal()), /changed/)
  assert.equal(calls, 1); assert.equal(f.commits.length, 0); assert.equal(f.failures.length, 1)
})
test('failed commit is not retried or treated as observed success', async () => {
  const f = fixture(); let commits = 0
  f.port.commit = async () => { commits++; return false }
  await assert.rejects(discovery.discoverStorageBucket(f.port, signal()), /not committed/)
  assert.equal(commits, 1); assert.equal(f.failures.length, 1)
})
test('listing errors never dispatch info or commit', async () => {
  const f = fixture(); let infos = 0
  f.port.list = async () => ({ data: null, error: Error('denied') })
  f.port.info = async () => { infos++; return { data: identity, error: null } }
  await assert.rejects(discovery.discoverStorageBucket(f.port, signal()))
  assert.equal(infos, 0); assert.equal(f.commits.length, 0)
})
test('bounded continuation stops after four pages without losing next cursor', async () => {
  const pages = Array.from({ length: 5 }, (_, i) => ({ objects: [{ name: `nested/${i}`, id }], folders: [], hasNext: true, nextCursor: `cursor-${i}` }))
  const f = fixture(pages)
  const r = await discovery.discoverStorageBucket(f.port, signal())
  assert.equal(f.commits.length, 4); assert.equal(r.state, 'inventory'); assert.equal(f.commits[3].next, 'cursor-3')
})
for (const state of ['disabled', 'idle', 'busy', 'review']) test(`no Storage requests for ${state} scan`, async () => {
  const f = fixture(); f.port.claim = async () => ({ state })
  await discovery.discoverStorageBucket(f.port, signal())
  assert.equal(f.options.length, 0); assert.equal(f.commits.length, 0)
})
for (const patch of [{ version: null }, { id: '22222222-2222-4222-8222-222222222222' }, { bucketId: 'other' }, { name: 'other/path' }, { size: -1 }]) {
  test(`identity observation rejects ${JSON.stringify(patch)}`, () => assert.equal(discovery.catalogIdentity({ ...identity, ...patch }, path, id), null))
}
for (const unsafe of ['../x', '/x', 'x//y', 'x/./y', 'x/../y', 'x\\y', 'x\u0000y']) test(`unsafe catalogue key ${JSON.stringify(unsafe)}`, () => assert.equal(discovery.catalogPath(unsafe), false))
test('malformed folder listing is not accepted as full-bucket coverage', async () => {
  const f = fixture(); f.port.list = async () => ({ data: { objects: [], folders: [{ name: 'nested' }], hasNext: false }, error: null })
  await assert.rejects(discovery.discoverStorageBucket(f.port, signal()), /flat/)
  assert.equal(f.commits.length, 0)
})
test('aborted scan dispatches no claim', async () => {
  const f = fixture(), a = new AbortController(); let claims = 0
  f.port.claim = async () => { claims++; return {} }; a.abort()
  await assert.rejects(discovery.discoverStorageBucket(f.port, a.signal)); assert.equal(claims, 0)
})
const claim = { protocol: 2, policy: 'eventual_observation', bucket: 'order-files', path, object_id: id,
  storage_version: identity.version, bytes: identity.size, execution_id: id, attempt_id: id, claim_id: id }
function executor() {
  const events = []
  const port = {
    available: async () => true,
    claim: async () => claim,
    info: async () => { events.push('info'); return { data: identity, error: null } },
    recheck: async () => { events.push('recheck'); return true },
    remove: async c => { events.push(`remove:${c.path}`); assert.equal(c.storage_version, 'version-1'); return { outcome: 'acknowledged', response: {} } },
    absent: async () => { events.push('info-absence'); return { http_status: 400, status: 404, code: 'NoSuchKey' } },
    observe: async (_, outcome) => { events.push(outcome); return true },
  }
  return { port, events }
}
test('eligible exact-version removal is one request and an observation, never finality', async () => {
  const f = executor(), r = await cleanup.executeEventualCleanup(f.port, signal())
  assert.equal(r.status, 'operationally_absent'); assert.equal(r.objects, 1)
  assert.deepEqual(f.events, ['info', 'recheck', `remove:${path}`, 'info-absence', 'acknowledged'])
})
for (const patch of [{ id: '22222222-2222-4222-8222-222222222222' }, { version: 'replacement' }, { size: 13 }]) test(`replacement protected ${JSON.stringify(patch)}`, async () => {
  const f = executor(); f.port.info = async () => ({ data: { ...identity, ...patch }, error: null })
  const r = await cleanup.executeEventualCleanup(f.port, signal())
  assert.equal(r.status, 'protected'); assert.deepEqual(f.events, ['identity_mismatch'])
})
test('fresh protection recheck denies dispatch', async () => {
  const f = executor(); f.port.recheck = async () => false
  assert.equal((await cleanup.executeEventualCleanup(f.port, signal())).objects, 0)
  assert.deepEqual(f.events, ['info', 'identity_mismatch'])
})
test('ambiguous removal is recorded exactly once without replay', async () => {
  const f = executor(); let calls = 0
  f.port.remove = async () => { calls++; throw Error('lost response') }
  await assert.rejects(cleanup.executeEventualCleanup(f.port, signal()), /lost response/)
  assert.equal(calls, 1); assert.equal(f.events.at(-1), 'uncertain')
})
test('terminal provider rejection remains a durable retry observation', async () => {
  const f = executor(); f.port.remove = async () => ({ outcome: 'rejected', response: {} })
  assert.equal((await cleanup.executeEventualCleanup(f.port, signal())).status, 'rejected')
  assert.equal(f.events.at(-1), 'rejected')
})
test('failed observation never reports success or retries removal', async () => {
  const f = executor(); f.port.observe = async () => false
  await assert.rejects(cleanup.executeEventualCleanup(f.port, signal()), /unconfirmed/)
  assert.equal(f.events.filter(e => e.startsWith('remove:')).length, 1)
})
test('double failure retains the original dispatch error and observation failure', async () => {
  const f = executor()
  f.port.remove = async () => { throw Error('dispatch failed') }
  f.port.observe = async () => { throw Error('record failed') }
  await assert.rejects(cleanup.executeEventualCleanup(f.port, signal()), e => {
    assert.equal(e.errors.length, 2)
    assert.match(e.errors[0].message, /dispatch failed/); assert.match(e.errors[1].message, /record failed/)
    return true
  })
})
test('missing operational claim does not touch Storage', async () => {
  const f = executor(); f.port.claim = async () => null
  assert.equal((await cleanup.executeEventualCleanup(f.port, signal())).status, 'idle'); assert.equal(f.events.length, 0)
})
test('invalid policy cannot invoke Storage', async () => {
  const f = executor(); f.port.claim = async () => ({ ...claim, policy: 'permanent_finality' })
  await assert.rejects(cleanup.executeEventualCleanup(f.port, signal()), /Invalid/); assert.equal(f.events.length, 0)
})
test('SQL preparation preserves security, terminal evidence, daily lease and uncertainty boundaries', () => {
  const sql = readFileSync(new URL('../../supabase/migrations/20261130110000_prepare_storage_api_eventual_cleanup.sql', import.meta.url), 'utf8')
  for (const fragment of ["next_start_at=statement_timestamp()+interval '24 hours'", 'FOR UPDATE SKIP LOCKED',
    "writer_phase='storage_accepted'", 'writer_closed_at>=storage_accepted_at', 'registration_blocked_at IS NOT NULL',
    'storage_model_digest IS NOT NULL', 'public.orders', 'public.payments', 'public.file_analyses',
    "g.sanitized_at+interval '24 hours'", "g.status='terminated'", 'api_cursor IS DISTINCT FROM p_cursor',
    'FORCE ROW LEVEL SECURITY', 'GRANTED BY postgres', "p_outcome='uncertain' THEN 'review'", "WHERE eventual_policy AND state='review'"])
    assert.ok(sql.includes(fragment), fragment)
  assert.ok(!/UPDATE\s+swiftpress_abandoned_drafts\.writes\s+SET\s+state/i.test(sql))
  assert.ok(!/UPDATE\s+swiftpress_abandoned_drafts\.coordinator\s+SET/i.test(sql))
  assert.ok(!/GRANT\s+[^;]+\s+TO\s+(?:PUBLIC|anon|authenticated)\s*;/i.test(sql))
  assert.ok(!/DELETE\s+FROM\s+storage\./i.test(sql))
})
