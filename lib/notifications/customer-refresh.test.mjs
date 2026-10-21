import assert from 'node:assert/strict'
import test from 'node:test'

import { customerOrderRefreshPath, customerRefreshSnapshot } from './customer-refresh.ts'

const loaded = { status: 'loaded', notifications: [{ id: 'private-notification' }], unreadCount: 1 }

test('matching server-authorized customer retains the snapshot', () => {
  assert.equal(customerRefreshSnapshot('customer-a', { customerId: 'customer-a', snapshot: loaded }), loaded)
})

test('mismatched server-authorized customer discards rows and unread count', () => {
  assert.deepEqual(customerRefreshSnapshot('customer-a', { customerId: 'customer-b', snapshot: loaded }), {
    status: 'error', notifications: [], unreadCount: 0,
  })
})

test('customer live route refresh is restricted to finalized order list and detail', () => {
  assert.equal(customerOrderRefreshPath('/orders'), true)
  assert.equal(customerOrderRefreshPath('/orders/00000000-0000-4000-8000-000000000001'), true)
  for (const path of ['/order/draft/00000000-0000-4000-8000-000000000001/configuration', '/orders/not-a-uuid', '/staff/orders', '/notifications']) {
    assert.equal(customerOrderRefreshPath(path), false)
  }
})
