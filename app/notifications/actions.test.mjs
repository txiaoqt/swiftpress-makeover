import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

import { parseNotificationSnapshot, uuidPattern } from '../../lib/notifications/types.ts'

const code = ts.transpileModule(readFileSync(new URL('./actions.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS },
}).outputText
const id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'

function loadActions({ rpcResult = { data: true, error: null } } = {}) {
  const calls = []
  const supabase = { rpc: async (name, args) => { calls.push({ name, args }); return rpcResult } }
  const loadedModule = { exports: {} }
  const dependencies = {
    '../../lib/notifications/server': {
      getNotifications: async () => ({ status: 'loaded', notifications: [], unreadCount: 0 }),
      getStaffNotificationRefresh: async role => ({ scope: { role, profileId: id, branchId: null }, snapshot: { status: 'loaded', notifications: [], unreadCount: 0 } }),
      notificationClient: async role => {
        if (!['customer', 'branch_admin', 'super_admin'].includes(role)) throw new Error('Role denied')
        return { supabase }
      },
    },
    '../../lib/notifications/types': { parseNotificationSnapshot, uuidPattern },
    '../../lib/auth/registered-customer': { requireRegisteredCustomer: async () => ({ supabase, customerId: id }) },
  }
  new Function('module', 'exports', 'require', code)(loadedModule, loadedModule.exports, name => {
    assert.ok(name in dependencies, `Unexpected import ${name}`)
    return dependencies[name]
  })
  return { actions: loadedModule.exports, calls }
}

test('existing mark-read action still selects the protected own-row RPC by role', async () => {
  for (const role of ['branch_admin', 'super_admin', 'customer']) {
    const { actions, calls } = loadActions()
    assert.deepEqual(await actions.markNotificationReadAction(role, id), { status: 'success' })
    assert.deepEqual(calls, [{
      name: role === 'customer' ? 'mark_my_notification_read' : 'mark_my_staff_notification_read',
      args: { p_notification_id: id },
    }])
  }
})

test('mark-read invalid IDs and unavailable or denied RPCs remain fail closed', async () => {
  const invalid = loadActions()
  assert.deepEqual(await invalid.actions.markNotificationReadAction('branch_admin', 'bad'), { status: 'error' })
  assert.equal(invalid.calls.length, 0)
  for (const [rpcResult, expected] of [
    [{ data: null, error: { code: 'PGRST202' } }, 'missing'],
    [{ data: null, error: { code: '42501' } }, 'error'],
    [{ data: false, error: null }, 'error'],
  ]) {
    const { actions } = loadActions({ rpcResult })
    assert.deepEqual(await actions.markNotificationReadAction('super_admin', id), { status: expected })
  }
})

test('customer B1 and staff refresh exports remain callable without changing generic reads', async () => {
  const { actions, calls } = loadActions({ rpcResult: { data: { notifications: [], unread_count: 0 }, error: null } })
  assert.equal((await actions.loadCustomerNotificationRefreshAction()).customerId, id)
  assert.deepEqual((await actions.loadStaffNotificationRefreshAction('super_admin')).scope, {
    role: 'super_admin', profileId: id, branchId: null,
  })
  assert.equal((await actions.loadNotificationsAction('branch_admin')).status, 'loaded')
  assert.equal(calls[0].name, 'get_my_notifications')
})

test('mark-all action selects only the caller-scoped RPC for each existing inbox role', async () => {
  for (const role of ['customer', 'branch_admin', 'super_admin']) {
    const { actions, calls } = loadActions()
    assert.deepEqual(await actions.markAllNotificationsReadAction(role), { status: 'success' })
    assert.deepEqual(calls, [{
      name: role === 'customer' ? 'mark_all_my_notifications_read' : 'mark_all_my_staff_notifications_read',
      args: undefined,
    }])
  }
})

test('mark-all denies unsupported roles and fails closed on RPC errors', async () => {
  const invalid = loadActions()
  assert.deepEqual(await invalid.actions.markAllNotificationsReadAction('guest'), { status: 'error' })
  assert.equal(invalid.calls.length, 0)
  for (const [rpcResult, expected] of [
    [{ data: null, error: { code: 'PGRST202' } }, 'missing'],
    [{ data: null, error: { code: '42501' } }, 'error'],
    [{ data: false, error: null }, 'error'],
  ]) {
    const { actions } = loadActions({ rpcResult })
    assert.deepEqual(await actions.markAllNotificationsReadAction('customer'), { status: expected })
  }
})
