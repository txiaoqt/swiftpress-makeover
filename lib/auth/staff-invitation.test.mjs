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
    if (name === 'react/jsx-runtime') return require(name)
    throw new Error('Unexpected dependency: ' + name)
  })
  return mod.exports
}
const onboarding = { staffOnboardingContext: (claims, branchId) => ({ profileId: claims.sub, branchId }), recordStaffOnboarding: async () => false }
const redirect = path => { throw new Error('REDIRECT:' + path) }
function invitation({ invalid = false, noSession = false, claimsId = id, role = 'branch_admin', branchId = branch, throwVerification = false } = {}) {
  const calls = [], markers = []
  const supabase = { auth: {
    verifyOtp: async input => { calls.push(input); if (throwVerification) throw new Error('private token error'); return { data: invalid ? {} : { user: { id }, session: noSession ? null : {} }, error: invalid ? { message: 'private token error' } : null } },
    signOut: async input => { calls.push({ signOut: input }); return {} },
    getClaims: async () => ({ data: { claims: { sub: claimsId } }, error: null }),
  }, rpc: async name => ({ data: name === 'current_user_role' ? role : branchId, error: null }) }
  const actions = load('app/auth/staff-invite/actions.ts', {
    'next/navigation': { redirect }, 'next/headers': { cookies: async () => ({ set: (...args) => markers.push(args) }) },
    '../../../lib/supabase/server': { createClient: async () => supabase },
    '../../../lib/auth/staff-onboarding': onboarding,
  })
  return { actions, calls, markers }
}

test('valid staff invite verifies invite OTP and session/role/branch before issuing password marker', async () => {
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

test('password setup remains bound to marker/session/active role/branch and normal staff sign-in', async () => {
  for (const valid of [true, false]) {
    let updates = 0, signedOut = false, deleted = false
    const supabase = { auth: {
      getClaims: async () => ({ data: { claims: { sub: valid ? id : branch } }, error: null }),
      updateUser: async input => { assert.deepEqual(input, { password: 'synthetic-password' }); updates++; return {} },
      signOut: async () => { signedOut = true; return {} },
    }, rpc: async name => ({ data: name === 'current_user_role' ? 'branch_admin' : branch, error: null }) }
    const flow = load('app/auth/staff-invite/setup/actions.ts', {
      'next/navigation': { redirect },
      'next/headers': { cookies: async () => ({ get: () => ({ value: id }), delete: () => { deleted = true } }) },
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
    'next/link': { default: ({ children, ...props }) => React.createElement('a', props, children) },
    '@/lib/public/shop-branding': { getPublicShopBranding: async () => ({ shop_name: 'SwiftPress' }) },
  })
  const html = renderToStaticMarkup(await view.default())
  assert.match(html, /Branch Admin invitation could not be completed/)
  assert.match(html, /Contact your Super Admin/)
  assert.doesNotMatch(html, /Google|Registered Customer|token_hash|isolated-test-token/)
  assert.equal(view.metadata.referrer, 'no-referrer')
  assert.equal(view.metadata.robots.index, false)
})

test('onboarding preserves staff page/error presentation and unrelated customer security source', () => {
  for (const path of ['app/auth/staff-invite/page.tsx', 'app/auth/staff-invite/setup/page.tsx']) {
    const before = execFileSync('git', ['show', '403fca39de6834bbb17fd45fcd84a64c34b0dd32:' + path], { encoding: 'utf8' })
    assert.equal(read(path), before.replaceAll("redirect('/auth/error')", "redirect('/auth/staff-invite/error')"))
  }
  for (const path of ['app/auth/callback/route.ts', 'app/auth/error/page.tsx', 'lib/super-admin/staff-management.ts', 'supabase/templates/invite.html', 'supabase/config.toml']) {
    assert.equal(read(path), execFileSync('git', ['show', '403fca39de6834bbb17fd45fcd84a64c34b0dd32:' + path], { encoding: 'utf8' }))
  }
})
