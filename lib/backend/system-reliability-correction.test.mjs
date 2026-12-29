import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
import { createClient } from '@supabase/supabase-js'

const root = new URL('../../', import.meta.url)
function load(name, dependencies = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(name, root), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, require: name => {
    if (name === 'server-only') return {}
    if (name === 'react') return { cache: fn => fn }
    if (Object.hasOwn(dependencies, name)) return dependencies[name]
    throw Error(`Missing test dependency ${name}`)
  }, console: { error() {} }, setTimeout: done => { done(); return 1 }, clearTimeout() {},
    process: { env: { NODE_ENV: 'test' } }, URL, Request, AbortController, AbortSignal, Math, Set, Error, Response, FormData })
  return exports
}
const failures = load('lib/backend/rpc-failure.ts')
const recovery = () => load('lib/backend/read-recovery.ts', { './rpc-failure': failures })

for (const fault of ['network', '503', '504']) test(`installed SDK ${fault} response is retried once for an allowlisted read`, async () => {
  let calls = 0
  const client = createClient('https://audit.invalid', 'synthetic-key', { auth: { persistSession: false, autoRefreshToken: false }, global: { fetch: async () => {
    if (++calls === 1) {
      if (fault === 'network') throw new TypeError('private network details')
      return new Response(JSON.stringify({ message: 'temporarily unavailable' }), { status: Number(fault), headers: { 'Content-Type': 'application/json' } })
    }
    return Response.json({ current: true })
  } } })
  const result = await recovery().readWithRecovery('get_manual_service_configuration', () => client.rpc('get_manual_service_configuration'))
  assert.equal(result.error, null)
  assert.equal(result.data.current, true)
  assert.equal(calls, 2)
})

test('business-state rejection remains permanent even with a misleading HTTP status', async () => {
  let calls = 0
  const response = { error: { code: 'PT409' }, status: 503 }
  assert.equal(await recovery().readWithRecovery('get_manual_service_configuration', async () => { calls++; return response }), response)
  assert.equal(calls, 1)
})

const id = '00000000-0000-4000-8000-000000000001'
const branch = '00000000-0000-4000-8000-000000000002'
function guest(response) {
  return load('lib/auth/guest-session.ts', {
    '@/web/customer-context.mjs': { cookies: async () => ({ get: key => ({ value: key === 'swiftpress_guest_session' ? id : 'a'.repeat(64) }) }) },
    '../supabase/admin': { createAdminClient: () => ({ rpc: async () => response }) },
  })
}
test('Guest timeout is unavailable, while an explicitly invalid credential is rejected', async () => {
  await assert.rejects(guest({ error: { code: '57014' }, data: null }).getGuestSession(), /temporarily unavailable/)
  assert.equal(await guest({ error: { code: '28000' }, data: null }).getGuestSession(), null)
  await assert.rejects(guest({ error: null, data: { session_id: id, branch_id: 'wrong' } }).getGuestSession(), /invalid response/)
})

for (const failingRead of ['current_user_role', 'current_branch_id']) test(`login ${failingRead} outage preserves the verified session without granting access`, async () => {
  let signedOut = 0
  const client = { auth: { signInWithPassword: async () => ({ data: { user: { id }, session: { access_token: 'synthetic' } }, error: null }), signOut: async () => { signedOut++ } },
    rpc: async name => name === failingRead ? { data: null, error: { code: '57014' } } : { data: 'branch_admin', error: null } }
  const action = load('app/login/actions.ts', {
    '../../lib/backend/rpc-failure': failures, '@/web/invalidation': { revalidatePath() {} }, '@/web/nav': { redirect() { throw Error('must not redirect') } },
    '../../lib/auth/staff-onboarding': {}, '../../lib/auth/customer-session-state': { clearCustomerTransientSessionState: async () => {} }, '../../lib/supabase/server': { createClient: async () => client },
  })
  const form = new FormData(); form.set('email', 'audit@example.invalid'); form.set('password', 'synthetic')
  const result = await action.loginAction({ status: 'idle', message: '' }, form)
  assert.equal(result.status, 'error'); assert.match(result.message, /try again/); assert.equal(signedOut, 0)
})

test('OAuth verification outage preserves established Auth state and uses an unavailable message', async () => {
  let signedOut = 0
  const callback = load('app/auth/callback/route.ts', {
    '../../../lib/backend/rpc-failure': failures, '@/web/edge/runtime.mjs': { PortalResponse: { redirect: url => ({ location: url.href }) } },
    '../../../lib/auth/customer-session-state': { clearCustomerTransientSessionState: async () => {} },
    '../../../lib/supabase/config': { getSiteUrl: () => 'https://audit.invalid' }, '../../../lib/supabase/admin': {},
    '../../../lib/supabase/server': { createClient: async () => ({ auth: {
      exchangeCodeForSession: async () => ({ data: { session: {}, user: { id } }, error: null }),
      getClaims: async () => ({ data: null, error: { name: 'AuthRetryableFetchError', status: 503 } }),
      signOut: async () => { signedOut++ },
    } }) },
  })
  assert.match((await callback.GET(new Request('https://audit.invalid/auth/callback?code=synthetic'))).location, /reason=unavailable/)
  assert.equal(signedOut, 0)
})

test('claim lookup outage is not described as a bad PIN and never invokes release', async () => {
  const calls = []
  const actions = load('app/staff/order-verification/actions.ts', { '@/web/invalidation': { revalidatePath() {} }, '../../../lib/auth/branch-admin': {
    requireBranchAdmin: async () => ({ supabase: { rpc: async name => { calls.push(name); return { error: { code: '57014' }, data: null } } } }),
  } })
  assert.match((await actions.matchClaimOrderAction({ mode: 'pin', pin: '123456' })).error, /temporarily unavailable/)
  assert.match((await actions.verifyAndReleaseOrderAction({ mode: 'pin', pin: '123456' }, id)).error, /temporarily unavailable/)
  assert.deepEqual(calls, ['match_branch_admin_claim_credential', 'match_branch_admin_claim_credential'])
})

test('repeated Guest observation errors stop after three settled attempts and expose recovery', async () => {
  const api = load('lib/guest/guest-analysis-observation.ts'), scheduled = []
  let calls = 0, unavailable = 0
  const observer = api.createGuestAnalysisObserver({ readStatus: async () => { calls++; throw Error('outage') }, onState() {}, onCompleted() {}, onExpired() {},
    onUnavailable() { unavailable++ }, schedule: fn => { scheduled.push(fn); return scheduled.length }, cancel() {},
  })
  observer.start(); await new Promise(resolve => setImmediate(resolve))
  for (let i = 0; i < 2; i++) { scheduled.shift()(); await new Promise(resolve => setImmediate(resolve)) }
  assert.equal(calls, 3); assert.equal(unavailable, 1); assert.equal(scheduled.length, 0)
})
