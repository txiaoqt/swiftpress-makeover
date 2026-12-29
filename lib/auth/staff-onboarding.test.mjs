import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const id = '00000000-0000-4000-8000-000000246011'
const branch = '00000000-0000-4000-8000-000000246001'
const generation = '00000000-0000-4000-8000-000000246111'
const session = '00000000-0000-4000-8000-000000246211'
const claims = { sub: id, session_id: session, app_metadata: { swiftpress_staff_invitation_generation: generation } }
const read = path => readFileSync(path, 'utf8')
function load(path, mocks) {
  const loadedModule = { exports: {} }
  const js = ts.transpileModule(read(path), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
  new Function('exports', 'module', 'require', js)(loadedModule.exports, loadedModule, name => {
    if (name in mocks) return mocks[name]
    if (name.endsWith('backend/rpc-failure')) return load('lib/backend/rpc-failure.ts', {})
    throw new Error('Unexpected dependency: ' + name)
  })
  return loadedModule.exports
}
const redirect = path => { throw new Error('REDIRECT:' + path) }
function helper(rpc = async () => ({ data: false, error: null })) {
  return load('lib/auth/staff-onboarding.ts', { 'server-only': {}, '../supabase/server': { createClient: () => { throw new Error('Unexpected fallback') } }, '../supabase/admin': { createAdminClient: () => ({ rpc }) } })
}

test('only protected app metadata and a verified session ID bind generation; user metadata is ignored', () => {
  const h = helper()
  assert.deepEqual(h.staffOnboardingContext(claims, branch), { profileId: id, branchId: branch, generation, sessionId: session })
  assert.equal(h.staffOnboardingContext({ sub: id, session_id: session, user_metadata: claims.app_metadata }, branch).generation, null)
  assert.throws(() => h.staffOnboardingContext({ ...claims, session_id: undefined }, branch))
  assert.throws(() => h.staffOnboardingContext({ ...claims, app_metadata: { swiftpress_staff_invitation_generation: 'forged' } }, branch))
})

test('service attestation fails closed on missing, malformed or rejected contract without exposing raw errors', async () => {
  for (const result of [{ data: null, error: { message: 'private detail', code: 'PGRST202' } }, { data: {}, error: null }, { data: false, error: { code: 'PT409' } }]) {
    const h = helper(async () => result)
    await assert.rejects(h.recordStaffOnboarding(h.staffOnboardingContext(claims, branch), 'setup'), error => !error.message.includes('private detail'))
  }
  let params
  const h = helper(async (name, input) => { assert.equal(name, 'swiftpress_record_staff_onboarding'); params = input; return { data: true, error: null } })
  assert.equal(await h.recordStaffOnboarding(h.staffOnboardingContext(claims, branch), 'login'), true)
  assert.equal(params.p_generation, generation)
  assert.equal(params.p_session_id, session)
})

function passwordFlow({ updateFails = false, signoutFails = false, attestationFails = null } = {}) {
  const events = []
  const h = helper()
  const supabase = { auth: {
    getClaims: async () => ({ data: { claims }, error: null }),
    updateUser: async () => { events.push('Auth-password'); return { error: updateFails ? {} : null } },
    signOut: async () => { events.push('Auth-signout'); return { error: signoutFails ? {} : null } },
  }, rpc: async name => ({ data: name === 'current_user_role' ? 'branch_admin' : branch, error: null }) }
  const actions = load('app/auth/staff-invite/setup/actions.ts', {
    '@/web/customer-context.mjs': { cookies: async () => ({ get: () => ({ value: id }), delete: () => events.push('delete-marker') }) },
    '@/web/nav': { redirect }, '../../../../lib/supabase/server': { createClient: async () => supabase },
    '../../../../lib/auth/staff-onboarding': { staffOnboardingContext: h.staffOnboardingContext, resolveStaffOnboardingContext: async c => h.staffOnboardingContext(c, branch), recordStaffOnboarding: async (_, event) => { events.push(event); if (event === attestationFails) throw new Error('Synthetic contract failure'); return false } },
  })
  return { actions, events }
}

test('setup and finish attest only after actual Auth success; checks precede mutation', async () => {
  const f = passwordFlow(), form = new FormData()
  form.set('password', 'synthetic-password'); form.set('confirmPassword', 'synthetic-password')
  assert.equal((await f.actions.setStaffInvitePasswordAction({}, form)).status, 'success')
  assert.deepEqual(f.events, ['check_setup', 'Auth-password', 'setup'])
  await assert.rejects(f.actions.finishStaffInviteAction(), /REDIRECT:\/login/)
  assert.deepEqual(f.events.slice(3), ['check_finish', 'Auth-signout', 'signout', 'delete-marker'])
  const badPassword = passwordFlow({ updateFails: true })
  assert.equal((await badPassword.actions.setStaffInvitePasswordAction({}, form)).status, 'error')
  assert.equal(badPassword.events.includes('setup'), false)
  const badCheck = passwordFlow({ attestationFails: 'check_setup' })
  assert.equal((await badCheck.actions.setStaffInvitePasswordAction({}, form)).status, 'error')
  assert.equal(badCheck.events.includes('Auth-password'), false)
  const badSignout = passwordFlow({ signoutFails: true })
  await assert.rejects(badSignout.actions.finishStaffInviteAction())
  assert.equal(badSignout.events.includes('signout'), false)
})

function loginFlow({ role = 'branch_admin', reject = false, authFails = false, pending = false } = {}) {
  let effectiveRole = pending ? null : role
  const events = [], token = 'synthetic-password-session-token'
  const h = helper()
  const supabase = { auth: {
    signInWithPassword: async () => { events.push('password-login'); return { data: { user: { id }, session: { access_token: token } }, error: authFails ? {} : null } },
    getClaims: async jwt => { assert.equal(jwt, token); events.push('verified-password-claims'); return { data: { claims }, error: null } },
    signOut: async () => { events.push('signout'); return {} },
  }, rpc: async name => ({ data: name === 'current_user_role' ? effectiveRole : branch, error: null }) }
  const actions = load('app/login/actions.ts', {
    '@/web/invalidation': { revalidatePath: () => {} }, '@/web/nav': { redirect },
    '../../lib/auth/customer-session-state': { clearCustomerTransientSessionState: async () => {} },
    '../../lib/supabase/server': { createClient: async () => supabase },
    '../../lib/auth/staff-onboarding': { staffOnboardingContext: h.staffOnboardingContext, resolveStaffOnboardingContext: async c => h.staffOnboardingContext(c, branch), recordStaffOnboarding: async (_, event) => { assert.equal(event, 'login'); events.push('activation-gate'); if (!reject) effectiveRole = role; if (reject) throw new Error('Not ready'); return true } },
  })
  const form = new FormData(); form.set('email', 'synthetic@example.invalid'); form.set('password', 'synthetic-password')
  return { actions, events, form }
}

test('normal password login gates staff before dashboard; denied activation ends the session', async () => {
  const f = loginFlow()
  await assert.rejects(f.actions.loginAction({}, f.form), /REDIRECT:\/staff/)
  assert.deepEqual(f.events, ['password-login', 'verified-password-claims', 'activation-gate'])
  const denied = loginFlow({ reject: true })
  assert.equal((await denied.actions.loginAction({}, denied.form)).status, 'error')
  assert.equal(denied.events.at(-1), 'signout')
  const invalid = loginFlow({ authFails: true })
  assert.equal((await invalid.actions.loginAction({}, invalid.form)).status, 'error')
  assert.equal(invalid.events.includes('activation-gate'), false)
})

test('customer and Super Admin login paths do not invoke staff onboarding', async () => {
  for (const [role, destination] of [['customer', '/branch-selection'], ['super_admin', '/super-admin']]) {
    const f = loginFlow({ role })
    await assert.rejects(f.actions.loginAction({}, f.form), new RegExp('REDIRECT:' + destination + '$'))
    assert.deepEqual(f.events, ['password-login'])
  }
})


test('new invitation actions bind server-minted protected Auth metadata to the atomic generation-aware RPC', async () => {
  for (const kind of ['branches', 'staff']) {
    let createdInput, mutation
    const admin = { auth: { admin: {
      createUser: async input => { createdInput = input; return { data: { user: { id, email: input.email } }, error: null } },
      inviteUserByEmail: async (email, options) => { assert.equal(options.redirectTo, 'https://swiftpress-staging.vercel.app/auth/staff-invite'); return { data: { user: { id, email } }, error: null } },
    } } }
    const supabase = { rpc: async (name, params) => { if (name === 'get_super_admin_staff_onboarding_capability') return { data: 1, error: null }; mutation = { name, params }; return { data: kind === 'branches' ? branch : id, error: null } } }
    const mocks = {
      '@/web/invalidation': { revalidatePath: () => {} }, 'node:crypto': { randomUUID: () => generation },
      '../../../lib/auth/super-admin': { requireSuperAdmin: async () => ({ supabase }) },
      '../../../lib/supabase/admin': { createAdminClient: () => admin },
      '../../../lib/supabase/config': { getStaffSiteUrl: () => 'https://swiftpress-staging.vercel.app' },
      '../../../lib/super-admin/branch-management': { getBranchManagement: async () => ({ branches: [] }) },
      '../../../lib/super-admin/staff-management': { getStaffManagement: async () => ({ branches: [{ id: branch, current_branch_admin_profile_id: null }], staff: [] }) },
    }
    const actions = load('app/super-admin/' + kind + '/actions.ts', mocks)
    const form = new FormData()
    for (const [key, value] of Object.entries({ name: 'Synthetic Branch', address: 'QA', fullName: 'Synthetic Admin', email: 'admin@example.invalid', branchId: branch, expectedCurrentAdminId: '', invitationGeneration: 'untrusted-form-input' })) form.set(key, value)
    const result = await (kind === 'branches' ? actions.createBranchAction({}, form) : actions.createStaffAction({}, form))
    assert.equal(result.status, 'success')
    assert.deepEqual(createdInput.app_metadata, { swiftpress_staff_invitation_generation: generation })
    assert.equal(mutation.params.p_invitation_generation, generation)
    assert.equal(mutation.name, kind === 'branches' ? 'create_branch_with_invited_admin' : 'replace_branch_admin_with_invitation')
  }
})


test('application-first missing contract permits only a verified active legacy assignment, never pending activation', async () => {
  for (const active of [true, false]) {
    const rows = { branches: { is_active: active }, profiles: { id, role: 'branch_admin', branch_id: branch, is_active: true } }
    const h = load('lib/auth/staff-onboarding.ts', { 'server-only': {}, '../supabase/server': { createClient: () => { throw new Error('Unexpected fallback') } }, '../supabase/admin': { createAdminClient: () => ({
      rpc: async () => ({ data: null, error: { code: 'PGRST202' } }),
      from: table => ({ select: () => ({ eq: () => ({ maybeSingle: async () => ({ data: rows[table], error: null }) }) }) }),
    }) } })
    if (active) assert.equal(await h.recordStaffOnboarding(h.staffOnboardingContext(claims, branch), 'login'), false)
    else await assert.rejects(h.recordStaffOnboarding(h.staffOnboardingContext(claims, branch), 'login'))
    await assert.rejects(h.recordStaffOnboarding(h.staffOnboardingContext(claims, branch), 'accepted'))
  }
})

test('creation capability absence stops before reserving an Auth identity or sending an invite', async () => {
  const requests = []
  const actions = load('app/super-admin/branches/actions.ts', {
    '@/web/invalidation': { revalidatePath: () => {} }, 'node:crypto': { randomUUID: () => generation },
    '../../../lib/auth/super-admin': { requireSuperAdmin: async () => ({ supabase: { rpc: async name => { requests.push(name); return { data: null, error: { code: 'PGRST202' } } } } }) },
    '../../../lib/supabase/admin': { createAdminClient: () => { throw new Error('Auth must not be touched') } },
    '../../../lib/supabase/config': { getStaffSiteUrl: () => 'https://swiftpress-staging.vercel.app' },
    '../../../lib/super-admin/branch-management': { getBranchManagement: async () => ({ branches: [] }) },
  })
  const form = new FormData()
  for (const [key, value] of Object.entries({ name: 'QA', address: 'QA', fullName: 'Admin', email: 'qa@example.invalid' })) form.set(key, value)
  const result = await actions.createBranchAction({}, form)
  assert.equal(result.status, 'error')
  assert.match(result.message, /No account or invitation was created/)
  form.set('branchId', branch)
  assert.equal((await actions.activateBranchAction({}, form)).status, 'error')
  assert.deepEqual(requests, ['get_super_admin_staff_onboarding_capability', 'get_super_admin_staff_onboarding_capability'])
})

test('onboarding-only assignment uses the verified subject and rejects malformed or denied present responses', async () => {
  const calls=[]
  const h=helper(async (name, input) => { calls.push([name,input]); return {data:branch,error:null} })
  assert.deepEqual(await h.resolveStaffOnboardingContext(claims), h.staffOnboardingContext(claims,branch))
  assert.deepEqual(calls,[['get_staff_onboarding_assignment',{p_profile_id:id}]])
  for(const result of [{data:null,error:null},{data:{branch_id:branch},error:null},{data:branch,error:{code:'42501'}},{data:null,error:{code:'PT409'}}]) {
    await assert.rejects(helper(async()=>result).resolveStaffOnboardingContext(claims))
  }
  await assert.rejects(h.resolveStaffOnboardingContext({...claims,sub:'invalid'}))
})
test('only missing onboarding-assignment RPC codes permit the protected legacy helper fallback', async () => {
  for(const code of ['PGRST202','42883']) {
    const h=load('lib/auth/staff-onboarding.ts',{'server-only':{},
      '../supabase/admin':{createAdminClient:()=>({rpc:async()=>({data:null,error:{code}})})},
      '../supabase/server':{createClient:async()=>({rpc:async name=>({data:name==='current_user_role'?'branch_admin':branch,error:null})})}})
    assert.equal((await h.resolveStaffOnboardingContext(claims)).branchId,branch)
  }
})
test('invite acceptance uses the onboarding-only path while ordinary operations are denied', async () => {
  const events=[]
  const actions=load('app/auth/staff-invite/actions.ts',{
    '../../../lib/supabase/admin':{createAdminClient:()=>{throw Error('Ordinary invite must not require recovery')}},
    '@/web/nav':{redirect},'@/web/customer-context.mjs':{cookies:async()=>({set:()=>events.push('setup-marker')})},
    '../../../lib/supabase/server':{createClient:async()=>({auth:{
      verifyOtp:async()=>({data:{user:{id},session:{access_token:'synthetic'}},error:null}),
      getClaims:async()=>({data:{claims},error:null}),signOut:async()=>({})},
      rpc:async()=>{throw new Error('Operational helper must not precede acceptance')}})},
    '../../../lib/auth/staff-onboarding':{resolveStaffOnboardingContext:async c=>{assert.equal(c.sub,id);events.push('onboarding-assignment');return helper().staffOnboardingContext(c,branch)},
      recordStaffOnboarding:async(_,event)=>events.push(event)}})
  const form=new FormData();form.set('tokenHash','synthetic-token')
  await assert.rejects(actions.continueStaffInviteAction(form),/REDIRECT:\/auth\/staff-invite\/setup/)
  assert.deepEqual(events,['onboarding-assignment','accepted','setup-marker'])
})

test('pending operational role can complete normal password onboarding then rechecks effective role and branch', async () => {
 const f = loginFlow({pending:true})
 await assert.rejects(f.actions.loginAction({},f.form), /REDIRECT:\/staff/)
 assert.equal(f.events.filter(e=>e==='activation-gate').length,2)
 const denied=loginFlow({pending:true,reject:true})
 assert.equal((await denied.actions.loginAction({},denied.form)).status,'error')
 assert.equal(denied.events.at(-1),'signout')
})
