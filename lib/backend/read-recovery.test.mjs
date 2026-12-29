import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import vm from 'node:vm'

function load(path, dependencies = {}, timers = [], logs = []) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, require: name => dependencies[name], AbortSignal,
    setTimeout: (done, delay) => { timers.push(delay); done() },
    console: { error: (...args) => logs.push(args) }, Math })
  return exports
}
const diagnostic = load('./rpc-failure.ts')

test('branch selection retries only failed reads and never replays a draft change', async () => {
  const branchId = '00000000-0000-4000-8000-000000000001'
  const calls = { role: 0, branch: 0, write: 0, cookie: 0 }
  let role = 'customer'
  const query = read => ({
    select() { return this }, eq() { return this }, maybeSingle() { return this },
    abortSignal(signal) { assert.ok(signal instanceof AbortSignal); return this },
    retry(enabled) { assert.equal(enabled, false); return Promise.resolve(read()) },
  })
  const unavailable = { status: 0, error: { code: '' }, data: null }
  const client = {
    auth: { getClaims: async () => ({ data: { claims: { sub: 'customer' } } }) },
    from(name) {
      assert.equal(name, 'public_active_branches')
      return query(() => { calls.branch++; return { data: { id: branchId }, error: null } })
    },
    rpc(name) {
      if (name === 'current_user_role') return query(() =>
        ++calls.role === 1 ? unavailable : { data: role, error: null })
      assert.equal(name, 'change_registered_customer_submission_branch')
      calls.write++
      return unavailable
    },
  }
  const navigation = { redirect(path) { throw Error(path) } }
  const auth = load('../auth/registered-customer.ts', {
    react: { cache: fn => fn }, '@/web/nav': navigation,
    '@/web/customer-context.mjs': { cookies: async () => new Map() },
    '../supabase/server': { createClient: async () => client },
    '../backend/rpc-failure': diagnostic,
    '../backend/read-recovery': load('./read-recovery.ts', { './rpc-failure': diagnostic }),
  })
  const actions = load('../../app/branch-selection/actions.ts', {
    '@/web/nav': navigation, '../../lib/auth/registered-customer': auth,
    '../../lib/auth/selected-branch': { isBranchUuid: id => id === branchId, setSelectedBranchId: () => calls.cookie++ },
    '../../lib/order/registered-customer-submission': { normalizeRegisteredCustomerSubmissionId: id => id || null },
  })
  const data = new FormData()
  data.set('branchId', branchId)
  const getClaims = client.auth.getClaims
  for (const error of [{ status: 503 }, { status: 429 }, { status: 0 }, { name: 'AuthRetryableFetchError' }]) {
    client.auth.getClaims = async () => ({ data: null, error })
    assert.equal((await actions.selectBranchAction({}, data)).status, 'error')
  }
  client.auth.getClaims = async () => { throw new TypeError('network failure') }
  assert.equal((await actions.selectBranchAction({}, data)).status, 'error')
  client.auth.getClaims = async () => ({ data: null, error: { status: 401 } })
  await assert.rejects(actions.selectBranchAction({}, data), /login/)
  assert.deepEqual(calls, { role: 0, branch: 0, cookie: 0, write: 0 })
  client.auth.getClaims = getClaims
  await assert.rejects(actions.selectBranchAction({}, data), /dashboard/)
  assert.deepEqual(calls, { role: 2, branch: 1, write: 0, cookie: 1 })
  data.set('submissionId', 'draft')
  assert.equal((await actions.selectBranchAction({}, data)).status, 'error')
  role = 'branch_admin'
  await assert.rejects(actions.selectBranchAction({}, data), /auth\/error/)
  assert.equal(calls.write, 1)
  assert.equal(calls.cookie, 1)
})

test('failure vocabulary distinguishes transaction aborts, permanent decisions and uncertainty', () => {
  for (const [code, category] of Object.entries({
    '57014': 'statement_timeout', '40001': 'serialization_failure', '40P01': 'deadlock',
    '55P03': 'lock_contention', 'PT409': 'business_state', '42501': 'authorization',
    '28000': 'invalid_session', '22023': 'invalid_input', 'PGRST202': 'missing_contract',
    '08006': 'uncertain_transport', 'PGRST003': 'temporary_unavailability',
  })) assert.equal(diagnostic.classifyRpcFailure({ code, message: 'private' }), category)
  assert.equal(diagnostic.classifyRpcFailure(new TypeError('private')), 'uncertain_transport')
})

for (const code of ['57014', '40001', '40P01', '55P03', 'PGRST003', '08006']) {
  test(`safe read retries ${code} once with bounded jitter and fresh authoritative output`, async () => {
    const delays = [], logs = []
    const api = load('./read-recovery.ts', { './rpc-failure': load('./rpc-failure.ts', {}, [], logs) }, delays)
    let calls = 0
    const final = { data: { current: true }, error: null }
    const result = await api.readWithRecovery('get_manual_service_configuration', async () =>
      ++calls === 1 ? { data: null, error: { code, message: 'customer secret' } } : final)
    assert.equal(result, final)
    assert.equal(calls, 2)
    assert.equal(delays.length, 1)
    assert.ok(delays[0] >= 100 && delays[0] <= 250)
    assert.ok(!JSON.stringify(logs).includes('customer secret'))
  })
}

test('persistent transient reads stop at two attempts; transport throws remain bounded', async () => {
  const api = load('./read-recovery.ts', { './rpc-failure': diagnostic })
  let calls = 0
  const response = { data: null, error: { code: '57014' } }
  assert.equal(await api.readWithRecovery('get_manual_service_configuration', async () => { calls++; return response }), response)
  assert.equal(calls, 2)
  calls = 0
  await assert.rejects(api.readWithRecovery('get_manual_service_configuration', async () => {
    calls++; throw new TypeError('network')
  }), /network/)
  assert.equal(calls, 2)
})

test('permanent errors and malformed successful responses are never retried or replaced', async () => {
  const api = load('./read-recovery.ts', { './rpc-failure': diagnostic })
  for (const error of [null, { code: '42501' }, { code: '28000' }, { code: 'PT409' },
    { code: 'PGRST202' }, { code: '42883' }, { code: '22023' }, { code: 'XX000' }]) {
    let calls = 0
    const response = { data: { malformed: true }, error }
    assert.equal(await api.readWithRecovery('get_manual_service_configuration', async () => { calls++; return response }), response)
    assert.equal(calls, 1)
  }
})
