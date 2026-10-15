import assert from 'node:assert/strict'
import test from 'node:test'

import { customerRefreshSnapshot } from './customer-refresh.ts'

const loaded = { status: 'loaded', notifications: [{ id: 'private-notification' }], unreadCount: 1 }

test('matching server-authorized customer retains the snapshot', () => {
  assert.equal(customerRefreshSnapshot('customer-a', { customerId: 'customer-a', snapshot: loaded }), loaded)
})

test('mismatched server-authorized customer discards rows and unread count', () => {
  assert.deepEqual(customerRefreshSnapshot('customer-a', { customerId: 'customer-b', snapshot: loaded }), {
    status: 'error', notifications: [], unreadCount: 0,
  })
})
