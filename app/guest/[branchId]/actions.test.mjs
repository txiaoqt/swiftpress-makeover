import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
const branchId = '00000000-0000-4000-8000-000000000001'
const sessionId = '00000000-0000-4000-8000-000000000002'
const closed = 'Walk-in session unavailable. Please come back during store operating hours.'
const unavailable = 'Unable to start a Walk-in session right now. Please try again later.'
const source = readFileSync(new URL('./actions.ts', import.meta.url), 'utf8')

function setup({ error = null, data = [{ session_id: sessionId, access_token: 'a'.repeat(64) }], existing = null, rpcThrows = false, sessionThrows = false, recovery = null } = {}) {
  const calls = { rpc: 0, cookies: [], revalidated: [] }
  const exports = {}
  const mocks = {
    '@/web/invalidation': { revalidatePath: (...args) => calls.revalidated.push(args) },
    '@/web/nav': { redirect: (path) => { throw new Error(`REDIRECT:${path}`) } },
    '../../../lib/auth/guest-session': {
      getGuestSession: async () => { if (sessionThrows) throw new Error('private failure'); return existing },
      setGuestCredentials: async (...args) => calls.cookies.push(args),
    },
    '../../../lib/guest/anchored-order-recovery': { recoverAnchoredGuestOrder: async () => recovery },
    '../../../lib/supabase/admin': { createAdminClient: () => ({ rpc: async (name, args) => {
      calls.rpc++
      assert.equal(name, 'create_guest_session')
      assert.deepEqual(JSON.parse(JSON.stringify(args)), { p_branch_id: branchId })
      if (rpcThrows) throw new Error('private failure')
      return { data, error }
    } }) },
  }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText,
    { exports, require: (name) => mocks[name] })
  return { calls, run: (id = branchId) => exports.startGuestSessionAction(id, { status: 'idle', message: '' }) }
}

test('only the exact authoritative hours error means closed', async () => {
  const flow = setup({ error: { code: '55000', message: 'SwiftPress Guest ordering is unavailable outside branch operating hours' } })
  assert.equal((await flow.run()).message, closed)
  assert.equal(flow.calls.cookies.length, 0)
  assert.equal(flow.calls.rpc, 1)
})

for (const error of [{ code: '55000', message: 'Another state conflict' }, { code: '57014', message: 'timeout' }, { code: '08006' }, { code: 'PGRST202' }, { code: 'XX000', message: 'SwiftPress Guest ordering is unavailable outside branch operating hours' }]) {
  test(`unrelated RPC failure ${error.code} stays neutral`, async () => {
    const flow = setup({ error })
    assert.equal((await flow.run()).message, unavailable)
    assert.equal(flow.calls.cookies.length, 0)
    assert.equal(flow.calls.rpc, 1)
  })
}

test('network and session-read exceptions return a safe neutral message', async () => {
  for (const options of [{ rpcThrows: true }, { sessionThrows: true }]) {
    const flow = setup(options)
    assert.equal((await flow.run()).message, unavailable)
    assert.equal(flow.calls.cookies.length, 0)
  }
})

for (const data of [null, {}, [], [null], ['invalid'], [{ session_id: 'bad', access_token: 'a'.repeat(64) }], [{ session_id: sessionId, access_token: '' }], [{ session_id: sessionId, access_token: 'a'.repeat(64) }, {}]]) {
  test(`malformed response ${JSON.stringify(data)} fails closed`, async () => {
    const flow = setup({ data })
    assert.equal((await flow.run()).message, unavailable)
    assert.equal(flow.calls.cookies.length, 0)
  })
}

test('invalid QR, inactive/missing branch, and expiry remain distinct', async () => {
  const invalid = setup()
  assert.equal((await invalid.run('not-a-uuid')).message, 'This branch QR code is invalid.')
  assert.equal(invalid.calls.rpc, 0)
  assert.equal((await setup({ error: { code: '22023' } }).run()).message, 'This SwiftPress branch is unavailable.')
  assert.match((await setup({ error: { code: '28000' } }).run()).message, /Walk-in session has expired/)
})

test('different-branch session never creates or replaces credentials', async () => {
  const flow = setup({ existing: { branchId: sessionId, status: 'open' } })
  assert.match((await flow.run()).message, /current Walk-in session belongs to another branch/)
  assert.equal(flow.calls.rpc, 0)
  assert.equal(flow.calls.cookies.length, 0)
})

test('successful creation preserves credential and redirect boundaries', async () => {
  const flow = setup()
  await assert.rejects(flow.run(), /REDIRECT:\/guest\/order\/new/)
  assert.deepEqual(flow.calls.cookies, [[sessionId, 'a'.repeat(64)]])
  assert.deepEqual(flow.calls.revalidated, [['/guest', 'layout']])
  assert.equal(flow.calls.rpc, 1)
})

test('existing and anchored sessions retain their recovery routes without creating sessions', async () => {
  for (const [status, recovery, path] of [['open', null, '/guest/order/new'], ['anchored', { orderId: sessionId }, `/guest/order/${sessionId}`], ['anchored', null, '/guest/session-ended']]) {
    const flow = setup({ existing: { branchId, status }, recovery })
    await assert.rejects(flow.run(), (error) => error.message === `REDIRECT:${path}`)
    assert.equal(flow.calls.rpc, 0)
    assert.equal(flow.calls.cookies.length, 0)
  }
})

test('customer session labels use Walk-in wording and retain the 30-minute promise', () => {
  for (const path of ['./page.tsx', '../session-ended/page.tsx', '../order/new/page.tsx', '../not-found.tsx', '../api/uploads/authorize/route.ts', '../api/uploads/process/route.ts', '../api/uploads/register/route.ts']) {
    const text = readFileSync(new URL(path, import.meta.url), 'utf8')
    assert.doesNotMatch(text, /Guest session/)
    assert.match(text, /Walk-in session/)
  }
  assert.match(readFileSync(new URL('./page.tsx', import.meta.url), 'utf8'), /Walk-in session is valid for 30 minutes/)
})
