import assert from 'node:assert/strict'
import { portals } from './portals.mjs'

const role = Deno.args[0] || 'customer'
const portal = portals.find((item) => item.role === role)
assert.ok(portal, 'Unknown portal')
const origins = {
  customer: 'https://test.example.invalid',
  branch_admin: 'https://staff.test.example.invalid',
  super_admin: 'https://admin.test.example.invalid',
}
const origin = origins[role]
Deno.env.set('NEXT_PUBLIC_SITE_URL', origins.customer)
Deno.env.set('NEXT_PUBLIC_STAFF_SITE_URL', origins.branch_admin)
Deno.env.set('NEXT_PUBLIC_ADMIN_SITE_URL', origins.super_admin)
Deno.env.set('NEXT_PUBLIC_SUPABASE_URL', 'https://api.example.invalid')
let handler
Deno.serve = (fn) => {
  handler = fn
}
await import('../supabase/functions/' + portal.functionName + '/index.ts')
assert.equal(typeof handler, 'function')
const send = (path, headers = {}, opts = {}) =>
  handler(
    new Request('https://api.example.invalid/functions/v1/' + portal.functionName + path, {
      method: 'POST',
      headers: { origin, 'x-swiftpress': '1', ...headers },
      ...opts,
    }),
  )
assert.equal((await send('/login', { origin: 'https://fake.invalid' })).status, 403)
assert.equal((await send('/login', { 'x-action': 'loadNotificationsAction' })).status, 404)
const recoveryCookie = 'swiftpress-' + role + '-state-swiftpress_password_recovery=active'
const ctx = await send('/', { 'x-session-context': '1', cookie: recoveryCookie })
assert.deepEqual(await ctx.json(), { branch: null, recovery: true })
const form = new FormData()
form.set('args', JSON.stringify([['value', {}], ['form', []]]))
const result = await send('/login', { 'x-action': 'loginAction' }, { body: form })
assert.equal(result.status, 404)
const headers = { 'x-login-session': '1', 'content-type': 'application/json' }
const subject = '00000000-0000-4000-8000-000000000001'
const body = JSON.stringify({ subject, role, branchId: null })
assert.equal((await send('/login', { ...headers, origin: 'https://fake.invalid' }, { body })).status, 403)
const completed = await send('/login', headers, { body })
assert.equal((await completed.json()).ok, role !== 'branch_admin')
const invalid = await send('/login', { ...headers, cookie: recoveryCookie }, { body })
assert.equal((await invalid.json()).ok, false)
assert.equal(invalid.headers.has('set-cookie'), false)
const other = await send('/login', headers, {
  body: JSON.stringify({ subject, role: role === 'customer' ? 'super_admin' : 'customer', branchId: null }),
})
assert.equal((await other.json()).ok, false)
console.log('Edge Function local handler checks passed for ' + role)
