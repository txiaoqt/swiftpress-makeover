import assert from 'node:assert/strict'
import test from 'node:test'

import { notificationHref, parseNotificationSnapshot } from './types.ts'

const request = '00000000-0000-4000-8000-000000208101'
const requesting = '00000000-0000-4000-8000-000000208001'
const fulfilling = '00000000-0000-4000-8000-000000208002'
const item = '00000000-0000-4000-8000-000000208021'
const actor = '00000000-0000-4000-8000-000000208011'
const transferEvent = {
  id: '00000000-0000-4000-8000-000000208201',
  event_id: '00000000-0000-4000-8000-000000208102',
  branch_id: requesting,
  event_type: 'interbranch_transfer_decided',
  order_id: null,
  inventory_item_id: item,
  title: 'Interbranch stock request approved',
  body: 'Stock transferred.',
  data: { request_id: request, decision: 'approved', requesting_branch_id: requesting,
    fulfilling_branch_id: fulfilling, inventory_item_id: item, quantity_base: 8,
    selected_quantity: 8, selected_unit: 'sheet', deciding_actor_id: actor },
  read_at: null,
  created_at: '2026-10-16T00:00:00Z',
}

test('Branch Admin can read the additive transfer event and open transfer history', () => {
  const snapshot = parseNotificationSnapshot({ notifications: [transferEvent], unread_count: 1 }, 'branch_admin', 20)
  assert.equal(snapshot.status, 'loaded')
  assert.equal(notificationHref(snapshot.notifications[0], 'branch_admin'), '/staff/inventory/transfers')
})

test('transfer event rejects mismatched branch, item, decision, or staff role', () => {
  const changes = [
    { branch_id: actor },
    { inventory_item_id: actor },
    { data: { ...transferEvent.data, decision: 'cancelled' } },
    { data: { ...transferEvent.data, quantity_base: 0 } },
  ]
  for (const change of changes) {
    assert.equal(parseNotificationSnapshot({ notifications: [{ ...transferEvent, ...change }],
      unread_count: 1 }, 'branch_admin', 20).status, 'error')
  }
  assert.equal(parseNotificationSnapshot({ notifications: [transferEvent], unread_count: 1 },
    'super_admin', 20).status, 'error')
})
