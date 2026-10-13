import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

import { parseNotificationSnapshot, uuidPattern } from './types.ts'
import { staffNotificationError } from './staff-refresh.ts'

const code = ts.transpileModule(readFileSync(new URL('./server.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS },
}).outputText
const profile = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const branch = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'

function loadServer({ role = 'branch_admin', currentRole = role, currentBranch = branch,
  subject = profile, databaseProfile = profile, response = { notifications: [], unread_count: 0 },
  readError = null, deny = false } = {}) {
  const calls = []
  const supabase = {
    auth: { getClaims: async () => ({ data: { claims: { sub: subject } }, error: null }) },
    rpc: async (name, args) => {
      calls.push({ name, args })
      if (name === 'current_profile_id') return { data: databaseProfile, error: null }
      if (name === 'current_user_role') return { data: currentRole, error: null }
      if (name === 'current_branch_id') return { data: currentBranch, error: null }
      if (name === 'get_my_staff_notifications') return { data: response, error: readError }
      throw new Error(`Unexpected RPC ${name}`)
    },
  }
  const loadedModule = { exports: {} }
  const dependencies = {
    'server-only': {},
    '../auth/registered-customer': { requireRegisteredCustomer: async () => { throw new Error('Customer helper used') } },
    '../auth/branch-admin': { requireBranchAdmin: async () => {
      if (deny || role !== 'branch_admin') throw new Error('Branch Admin denied')
      return { supabase, branchId: branch }
    } },
    '../auth/super-admin': { requireSuperAdmin: async () => {
      if (deny || role !== 'super_admin') throw new Error('Super Admin denied')
      return { supabase }
    } },
    './types': { parseNotificationSnapshot, uuidPattern },
    './staff-refresh': { staffNotificationError },
  }
  new Function('module', 'exports', 'require', code)(loadedModule, loadedModule.exports, (name) => {
    assert.ok(name in dependencies, `Unexpected import ${name}`)
    return dependencies[name]
  })
  return { getStaffNotificationRefresh: loadedModule.exports.getStaffNotificationRefresh, calls }
}

test('Branch Admin refresh tags an authorized branch and uses only the protected staff read', async () => {
  const { getStaffNotificationRefresh, calls } = loadServer()
  const result = await getStaffNotificationRefresh('branch_admin')
  assert.deepEqual(result.scope, { role: 'branch_admin', profileId: profile, branchId: branch })
  assert.deepEqual(result.snapshot, { status: 'loaded', notifications: [], unreadCount: 0 })
  assert.deepEqual(calls.filter(call => call.name === 'get_my_staff_notifications'), [
    { name: 'get_my_staff_notifications', args: { p_limit: 20 } },
  ])
})

test('Super Admin refresh tags a null branch', async () => {
  const { getStaffNotificationRefresh, calls } = loadServer({ role: 'super_admin' })
  const result = await getStaffNotificationRefresh('super_admin')
  assert.deepEqual(result.scope, { role: 'super_admin', profileId: profile, branchId: null })
  assert.equal(calls.some(call => call.name === 'current_branch_id'), false)
})

test('client role cannot bypass a role check or use customer access', async () => {
  await assert.rejects(loadServer({ role: 'branch_admin' }).getStaffNotificationRefresh('super_admin'))
  await assert.rejects(loadServer().getStaffNotificationRefresh('customer'))
  await assert.rejects(loadServer({ deny: true }).getStaffNotificationRefresh('branch_admin'))
})

test('identity mismatch and changed role or branch fail closed', async () => {
  await assert.rejects(loadServer({ databaseProfile: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc' }).getStaffNotificationRefresh('branch_admin'))
  await assert.rejects(loadServer({ currentRole: 'customer' }).getStaffNotificationRefresh('branch_admin'))
  await assert.rejects(loadServer({ currentBranch: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd' }).getStaffNotificationRefresh('branch_admin'))
})

test('only missing RPC codes return unavailable; malformed present and other errors fail closed', async () => {
  const missing = await loadServer({ readError: { code: 'PGRST202' } }).getStaffNotificationRefresh('branch_admin')
  assert.equal(missing.snapshot.status, 'missing')
  const malformed = await loadServer({ response: { notifications: 'invalid', unread_count: 0 } }).getStaffNotificationRefresh('branch_admin')
  assert.deepEqual(malformed.snapshot, staffNotificationError)
  const denied = await loadServer({ readError: { code: '42501' } }).getStaffNotificationRefresh('branch_admin')
  assert.deepEqual(denied.snapshot, staffNotificationError)
})
