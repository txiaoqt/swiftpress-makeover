import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { createRequire } from 'node:module'
const require = createRequire(import.meta.url)
const read = path => readFileSync(path, 'utf8').replace(/\r\n/g, '\n')
const id = '00000000-0000-4000-8000-000000000001'
const branch = '00000000-0000-4000-8000-000000000002'
function load(path, dependencies) {
  const mod = { exports: {} }
  const output = ts.transpileModule(read(path), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } }).outputText
  new Function('exports', 'module', 'require', output)(mod.exports, mod, name => {
    if (name in dependencies) return dependencies[name]
    if (name.endsWith('backend/rpc-failure')) return load('lib/backend/rpc-failure.ts', {})
    if (name === 'react/jsx-runtime') return require(name)
    throw new Error('Unexpected dependency: ' + name)
  })
  return mod.exports
}
const onboarding = { resolveStaffOnboardingContext: async claims => ({profileId:claims.sub,branchId:branch}), staffOnboardingContext: (claims, branchId) => ({ profileId: claims.sub, branchId }), recordStaffOnboarding: async () => false }
const redirect = path => { throw new Error('REDIRECT:' + path) }
function invitation({ invalid = false, noSession = false, claimsId = id, role = 'branch_admin', branchId = branch, throwVerification = false } = {}) {
  const calls = [], markers = []
  const supabase = { auth: {
    verifyOtp: async input => { calls.push(input); if (throwVerification) throw new Error('private token error'); return { data: invalid ? {} : { user: { id }, session: noSession ? null : {} }, error: invalid ? { message: 'private token error' } : null } },
    signOut: async input => { calls.push({ signOut: input }); return {} },
    getClaims: async () => ({ data: { claims: { sub: claimsId } }, error: null }),
  }, rpc: async name => ({ data: name === 'current_user_role' ? role : branchId, error: null }) }
  const actions = load('app/auth/staff-invite/actions.ts', {
    '@/web/nav': { redirect }, '@/web/customer-context.mjs': { cookies: async () => ({ set: (...args) => markers.push(args) }) },
    '../../../lib/supabase/server': { createClient: async () => supabase },
    '../../../lib/supabase/admin': { createAdminClient: () => { throw new Error('Invite must not use recovery authority') } },
    '../../../lib/auth/staff-onboarding': { ...onboarding, resolveStaffOnboardingContext: async claims => {
      if (role !== 'branch_admin' || branchId !== branch) throw new Error('Protected assignment unavailable')
      return { profileId: claims.sub, branchId }
    } },
  })
  return { actions, calls, markers }
}

test('valid staff invite verifies invite OTP and session/protected assignment before issuing password marker', async () => {
  const flow = invitation()
  const form = new FormData(); form.set('tokenHash', 'isolated-test-token')
  await assert.rejects(flow.actions.continueStaffInviteAction(form), /REDIRECT:\/auth\/staff-invite\/setup$/)
  assert.deepEqual(flow.calls, [{ token_hash: 'isolated-test-token', type: 'invite' }])
  assert.equal(flow.markers[0][0], 'swiftpress_staff_invite_setup')
  assert.equal(flow.markers[0][1], id)
  assert.equal(flow.markers[0][2].httpOnly, true)
  assert.equal(flow.markers[0][2].maxAge, 600)
})

test('expired, invalid, reused, missing-session, wrong-role, wrong-branch and mismatched claims fail closed with staff message', async () => {
  for (const scenario of [{ invalid: true }, { noSession: true }, { claimsId: branch }, { role: 'customer' }, { role: 'super_admin' }, { role: null }, { branchId: null }, { branchId: 'invalid' }, { throwVerification: true }]) {
    const flow = invitation(scenario)
    const form = new FormData(); form.set('tokenHash', 'isolated-test-token')
    await assert.rejects(flow.actions.continueStaffInviteAction(form), /REDIRECT:\/auth\/staff-invite\/error$/)
    assert.equal(flow.markers.length, 0)
    assert.deepEqual(flow.calls.at(-1), { signOut: { scope: 'local' } })
  }
  for (const token of ['', 'x'.repeat(2049)]) {
    const flow = invitation()
    const form = new FormData(); form.set('tokenHash', token)
    await assert.rejects(flow.actions.continueStaffInviteAction(form), /REDIRECT:\/auth\/staff-invite\/error$/)
    assert.equal(flow.markers.length, 0)
    assert.equal(flow.calls.length, 1)
  }
})

test('password setup remains bound to marker/session/onboarding assignment and normal staff sign-in', async () => {
  for (const valid of [true, false]) {
    let updates = 0, signedOut = false, deleted = false
    const supabase = { auth: {
      getClaims: async () => ({ data: { claims: { sub: valid ? id : branch } }, error: null }),
      updateUser: async input => { assert.deepEqual(input, { password: 'synthetic-password' }); updates++; return {} },
      signOut: async () => { signedOut = true; return {} },
    }, rpc: async name => ({ data: name === 'current_user_role' ? 'branch_admin' : branch, error: null }) }
    const flow = load('app/auth/staff-invite/setup/actions.ts', {
      '@/web/nav': { redirect },
      '@/web/customer-context.mjs': { cookies: async () => ({ get: () => ({ value: id }), delete: () => { deleted = true } }) },
      '../../../../lib/supabase/server': { createClient: async () => supabase },
      '../../../../lib/auth/staff-onboarding': onboarding,
    })
    const form = new FormData(); form.set('password', 'synthetic-password'); form.set('confirmPassword', 'synthetic-password')
    assert.equal((await flow.setStaffInvitePasswordAction({}, form)).status, valid ? 'success' : 'error')
    assert.equal(updates, valid ? 1 : 0)
    if (valid) {
      await assert.rejects(flow.finishStaffInviteAction(), /REDIRECT:\/login$/)
      assert.equal(signedOut, true); assert.equal(deleted, true)
    }
  }
})

test('error page is staff-specific and renders no request token or provider details', async () => {
  const view = load('app/auth/staff-invite/error/page.tsx', {
    '@/web/link': { default: ({ children, ...props }) => React.createElement('a', props, children) },
    '@/lib/public/shop-branding': { getPublicShopBranding: async () => ({ shop_name: 'SwiftPress' }) },
  })
  const html = renderToStaticMarkup(await view.default())
  assert.match(html, /Branch Admin invitation could not be completed/)
  assert.match(html, /Contact your Super Admin/)
  assert.doesNotMatch(html, /Google|Registered Customer|token_hash|isolated-test-token/)
  assert.equal(view.metadata.referrer, 'no-referrer')
  assert.equal(view.metadata.robots.index, false)
})

test('onboarding preserves unrelated immutable sources and validates the two approved changed contracts', async () => {
  for (const path of ['app/auth/staff-invite/page.tsx']) {
    const before = execFileSync('git', ['show', '71404f5c830c6a67baf1c1c6cc84fb0fbe796787:' + path], { encoding: 'utf8' })
    assert.equal(read(path), before.replace(/export const dynamic = 'force-dynamic'\r?\n/, '').replace("from 'next'", "from '@/web/metadata'").replace("from 'next/navigation'", "from '@/web/nav'").replaceAll("redirect('/auth/error')", "redirect('/auth/staff-invite/error')"))
  }
  for (const path of ['supabase/templates/invite.html', 'supabase/config.toml']) {
    assert.equal(read(path), execFileSync('git', ['show', '71404f5c830c6a67baf1c1c6cc84fb0fbe796787:' + path], { encoding: 'utf8' }))
  }
  await assertStaffSetupContract()
  await assertStaffDirectoryContract()
})

// Replaces only setup/page.tsx's historical whole-file equality under Architecture approval.
async function assertStaffSetupContract() {
 for (const failure of [null,'missing-marker','wrong-marker','missing-claims','claims-error','wrong-identity','invalid-assignment','stale-generation']) {
  const events=[]
  const claims={sub:failure==='wrong-identity'?branch:id,session_id:'synthetic-session'}
  const page=load('app/auth/staff-invite/setup/page.tsx',{
   '@/lib/public/shop-branding':{getPublicShopBranding:async()=>({shop_name:'SwiftPress'})},
   '@/web/customer-context.mjs':{cookies:async()=>({get:()=>failure==='missing-marker'?undefined:{value:failure==='wrong-marker'?branch:id}})},
   '@/web/nav':{redirect},
   '../../../../lib/supabase/server':{createClient:async()=>({auth:{getClaims:async()=>({data:failure==='missing-claims'?null:{claims},error:failure==='claims-error'?{}:null})},rpc:()=>{throw Error('Operational permissions must remain gated')}})},
   '../../../../lib/auth/staff-onboarding':{
    resolveStaffOnboardingContext:async verified=>{assert.equal(verified.sub,id);events.push('protected-assignment');if(failure==='invalid-assignment')throw Error('Unavailable current assignment');return {profileId:id,branchId:branch}},
    recordStaffOnboarding:async(context,event)=>{assert.equal(context.profileId,id);assert.equal(context.branchId,branch);assert.equal(event,'check_setup');events.push(event);if(failure==='stale-generation')throw Error('Stale generation')},
   },'./staff-invite-password-form':{StaffInvitePasswordForm:()=>React.createElement('p',null,'Staff password setup')},
  })
  if(failure) await assert.rejects(page.default(),/REDIRECT:\/auth\/staff-invite\/error$/)
  else {
   const html=renderToStaticMarkup(await page.default());assert.match(html,/Staff password setup/);assert.doesNotMatch(html,/token|synthetic-session/)
   assert.deepEqual(events,['protected-assignment','check_setup'])
  }
  assert.equal(page.metadata.referrer,'no-referrer');assert.equal(page.metadata.robots.index,false)
 }
}
// Replaces only staff-management.ts's historical whole-file equality. SQL Test 251
// independently proves protected current/historical assignment selection.
async function assertStaffDirectoryContract() {
 const snapshot=status=>({contract_version:2,display_name:'Super',counts:{total:1,active:status==='active'?1:0,inactive:status==='inactive'?1:0,pending:status.startsWith('pending')?1:0},
 branches:[{id:branch,name:'Synthetic',address:'Synthetic',is_active:true,current_branch_admin_profile_id:id}],
 staff:[{profile_id:id,full_name:'Admin',branch_id:branch,branch_name:'Synthetic',branch_is_active:true,is_active:true,operational_status:status,created_at:'2026-10-29T00:00:00Z',updated_at:'2026-10-29T00:00:00Z'}]})
 const run=(projection,{denied=false,identity=id,email='synthetic@example.invalid',authError=null}={})=>load('lib/super-admin/staff-management.ts',{
  'server-only':{},'../auth/super-admin':{requireSuperAdmin:async()=>{if(denied)throw Error('Super Admin required');return {supabase:{rpc:async()=>({data:projection,error:null})}}}},
  '../supabase/admin':{createAdminClient:()=>({auth:{admin:{getUserById:async requested=>{assert.equal(requested,id);return {data:{user:{id:identity,email}},error:authError}}}}})},
 }).getStaffManagement()
 for(const status of ['pending_invitation','pending_setup','active','inactive']) {
  const result=await run(snapshot(status));assert.equal(result.staff[0].operational_status,status);assert.equal(result.counts.active,status==='active'?1:0)
 }
 await assert.rejects(run(snapshot('active'),{denied:true}),/Super Admin required/)
 for(const bad of [{identity:branch},{email:''},{email:'invalid'},{authError:{code:'42501'}}])await assert.rejects(run(snapshot('active'),bad),/verify staff identity/)
 for(const mutate of [p=>p.staff[0].branch_id=null,p=>p.staff[0].branch_id=id,p=>p.branches[0].current_branch_admin_profile_id=null,p=>p.counts.total=2,p=>p.counts.active=1,p=>p.staff.push({...p.staff[0]})]) {
  const p=snapshot('pending_invitation');mutate(p);await assert.rejects(run(p),/Invalid staff/)
 }
}
