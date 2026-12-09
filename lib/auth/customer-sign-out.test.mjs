import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
function load(path, mocks, env = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, require: (name) => {
    if (name === 'server-only') return {}
    assert.ok(Object.hasOwn(mocks, name), `Unexpected dependency ${name}`)
    return mocks[name]
  }, process: { env }, AbortSignal, console: { error() {} } })
  return exports
}
function setup({ responses = [{ data: { protocol: 1, accepted: 1, already_canceled: 0, protected: 0,
  remaining: false }, error: null }], enabled = true, networkError = false, signOutError = false } = {}) {
  const calls = []
  let index = 0
  const client = {
    rpc: (name, args) => ({ abortSignal: async (signal) => {
      assert.ok(signal instanceof AbortSignal)
      assert.equal(name, 'cancel_registered_customer_drafts_for_logout')
      assert.deepEqual(Object.keys(args), ['p_limit'])
      assert.equal(args.p_limit, 10)
      calls.push('discover')
      if (networkError) throw new Error('private network detail')
      return responses[Math.min(index++, responses.length - 1)]
    } }),
    auth: { signOut: async (args) => {
      assert.equal(args.scope, 'local')
      calls.push('signOut')
      return { error: signOutError ? { message: 'private auth detail' } : null }
    } },
  }
  const cancellation = load('../order/registered-customer-logout-cancellation.ts', { '../backend/rpc-failure': { reportRpcFailure() {} } })
  const action = load('./customer-sign-out.ts', {
    'next/navigation': { unstable_rethrow(error) { if (error.message?.startsWith('REDIRECT:')) throw error }, redirect: (path) => { calls.push(path); throw new Error(`REDIRECT:${path}`) } },
    './customer-session-state': { clearCustomerTransientSessionState: async () => calls.push('clear') },
    '../supabase/server': { createClient: async () => client },
    '../order/registered-customer-active-order-cancellation': {
      requestRegisteredCustomerActiveOrderCancellation: async () => { calls.push('legacyCancellation'); return 'accepted' },
    },
    '../order/registered-customer-logout-cancellation': cancellation,
  }, enabled ? { SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED: 'true' } : {})
  return { calls, run: (form = new FormData()) => action.signOutRegisteredCustomerAction(form),
    discover: () => cancellation.cancelRegisteredCustomerDraftsForLogout(client) }
}

test('activated logout discovers drafts without a hidden submission field', async () => {
  const flow = setup()
  await assert.rejects(flow.run(), /REDIRECT:\/login/)
  assert.deepEqual(flow.calls, ['discover', 'signOut', 'clear', '/login'])
})

test('caller-supplied stale or foreign IDs cannot scope activated logout discovery', async () => {
  const form = new FormData()
  form.set('activeSubmissionId', 'another-customer-submission')
  const flow = setup()
  await assert.rejects(flow.run(form), /REDIRECT:\/login/)
  assert.deepEqual(flow.calls, ['discover', 'signOut', 'clear', '/login'])
})

test('protected drafts are retained while authenticated logout can complete', async () => {
  const flow = setup({ responses: [{ data: { protocol: 1, accepted: 0, already_canceled: 0,
    protected: 1, remaining: false }, error: null }] })
  const totals = await flow.discover()
  assert.equal(totals.protected, 1)
  await assert.rejects(flow.run(), /REDIRECT:\/login/)
  assert.equal(flow.calls.includes('legacyCancellation'), false)
})

test('a bounded continuation uses the database result rather than browser identities', async () => {
  const flow = setup({ responses: [
    { data: { protocol: 1, accepted: 10, already_canceled: 0, protected: 0, remaining: true }, error: null },
    { data: { protocol: 1, accepted: 2, already_canceled: 1, protected: 0, remaining: false }, error: null },
  ] })
  const totals = await flow.discover()
  assert.equal(totals.accepted, 12)
  assert.equal(totals.already_canceled, 1)
  assert.deepEqual(flow.calls, ['discover', 'discover'])
})

for (const response of [
  { data: null, error: { code: 'PGRST202' } },
  { data: null, error: { code: '42501' } },
  { data: { protocol: 1, accepted: 0, already_canceled: 0, protected: 0, remaining: false, paths: [] }, error: null },
  { data: { protocol: 1, accepted: 11, already_canceled: 0, protected: 0, remaining: false }, error: null },
  { data: { protocol: 1, accepted: 10, already_canceled: 1, protected: 0, remaining: false }, error: null },
]) {
  test(`invalid logout authority ${JSON.stringify(response)} preserves authentication for retry`, async () => {
    const flow = setup({ responses: [response] })
    const result = await flow.run()
    assert.match(result.message, response.error?.code === '42501' ? /Sign in again/ : /could not safely finish draft cancellation/)
    assert.equal(!!result.signInAgain, response.error?.code === '42501')
    assert.deepEqual(flow.calls, ['discover'])
  })
}

test('network failures expose a safe message and do not sign out or clear state', async () => {
  const flow = setup({ networkError: true })
  const result = await flow.run()
  assert.match(result.message, /could not safely finish/)
  assert.doesNotMatch(result.message, /private/)
  assert.deepEqual(flow.calls, ['discover'])
})

test('unfinished backlog is bounded to three batches and never reported as completed logout', async () => {
  const flow = setup({ responses: [{ data: { protocol: 1, accepted: 10, already_canceled: 0,
    protected: 0, remaining: true }, error: null }] })
  assert.match((await flow.run()).message, /unfinished draft cancellation work/)
  assert.deepEqual(flow.calls, ['discover', 'discover', 'discover'])
})

test('non-progressing backlog stops after one call', async () => {
  const flow = setup({ responses: [{ data: { protocol: 1, accepted: 0, already_canceled: 0,
    protected: 10, remaining: true }, error: null }] })
  assert.match((await flow.run()).message, /unfinished draft cancellation work/)
  assert.deepEqual(flow.calls, ['discover'])
})

test('auth failure preserves transient state and does not redirect', async () => {
  const flow = setup({ signOutError: true })
  assert.match((await flow.run()).message, /could not sign you out/)
  assert.deepEqual(flow.calls, ['discover', 'signOut'])
})

test('disabled lifecycle preserves the existing explicit-ID logout behavior', async () => {
  const form = new FormData()
  form.set('activeSubmissionId', 'existing-submission')
  const flow = setup({ enabled: false })
  await assert.rejects(flow.run(form), /REDIRECT:\/login/)
  assert.deepEqual(flow.calls, ['legacyCancellation', 'signOut', 'clear', '/login'])
})

for (const code of ['PGRST301','PGRST303']) {
  test(`expired or invalid session ${code} offers reauthentication without falsely signing out`, async () => {
    const flow = setup({ responses: [{data:null,error:{code}}] })
    const result = await flow.run()
    assert.equal(result.signInAgain,true)
    assert.match(result.message,/Sign in again/)
    assert.deepEqual(flow.calls,['discover'])
  })
}
