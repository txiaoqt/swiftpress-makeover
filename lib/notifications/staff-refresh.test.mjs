import assert from 'node:assert/strict'
import test from 'node:test'

import { staffNotificationError, staffNotificationScopeKey, staffRefreshSnapshot } from './staff-refresh.ts'

const branchScope = { role: 'branch_admin', profileId: 'a', branchId: 'b' }
const loaded = { status: 'loaded', notifications: [{ id: 'private-row' }], unreadCount: 1 }

test('matching branch identity keeps the server-verified snapshot', () => {
  assert.equal(staffRefreshSnapshot(branchScope, { scope: { ...branchScope }, snapshot: loaded }), loaded)
  assert.equal(staffNotificationScopeKey(branchScope), 'branch_admin:a:b')
})

test('profile, role, and branch mismatches discard rows and badge count', () => {
  for (const scope of [
    { ...branchScope, profileId: 'other' },
    { ...branchScope, role: 'super_admin', branchId: null },
    { ...branchScope, branchId: 'other' },
  ]) {
    assert.deepEqual(staffRefreshSnapshot(branchScope, { scope, snapshot: loaded }), staffNotificationError)
  }
})

test('Super Admin requires a null branch and rejects malformed or untrusted results', () => {
  const superScope = { role: 'super_admin', profileId: 'a', branchId: null }
  assert.equal(staffRefreshSnapshot(superScope, { scope: superScope, snapshot: loaded }), loaded)
  assert.deepEqual(staffRefreshSnapshot(superScope, { scope: { ...superScope, branchId: 'b' }, snapshot: loaded }), staffNotificationError)
  assert.deepEqual(staffRefreshSnapshot(superScope, { scope: superScope, snapshot: { status: 'loaded', notifications: 'bad', unreadCount: 1 } }), staffNotificationError)
  assert.deepEqual(staffRefreshSnapshot(superScope, { scope: superScope, snapshot: { status: 'error', notifications: loaded.notifications, unreadCount: 1 } }), staffNotificationError)
  assert.deepEqual(staffRefreshSnapshot(superScope, null), staffNotificationError)
})
