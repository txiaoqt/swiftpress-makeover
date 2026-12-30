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

const requestEvent = {
  ...transferEvent,
  id: '00000000-0000-4000-8000-000000208202', event_id: request,
  branch_id: fulfilling, event_type: 'interbranch_transfer_requested',
  title: 'Interbranch stock requested', body: 'Stock requested.',
  data: { request_id: request, requesting_branch_id: requesting, fulfilling_branch_id: fulfilling,
    inventory_item_id: item, quantity_base: 8, selected_quantity: 1,
    selected_unit: 'ream', requesting_actor_id: actor },
}

test('request-created events route eligible Branch and Super Admin recipients to protected transfer pages', () => {
  for (const role of ['branch_admin', 'super_admin']) {
    const snapshot = parseNotificationSnapshot({ notifications: [requestEvent], unread_count: 1 }, role, 20)
    assert.equal(snapshot.status, 'loaded')
    assert.equal(notificationHref(snapshot.notifications[0], role), role === 'super_admin'
      ? '/super-admin/inventory/transfers' : '/staff/inventory/transfers')
  }
})

test('request-created events reject cross-branch attribution and malformed immutable snapshots', () => {
  for (const change of [
    { branch_id: requesting },
    { data: { ...requestEvent.data, requesting_actor_id: null } },
    { data: { ...requestEvent.data, selected_quantity: 0 } },
    { data: { ...requestEvent.data, decision: 'approved' } },
  ]) assert.equal(parseNotificationSnapshot({ notifications: [{ ...requestEvent, ...change }], unread_count: 1 },
    'branch_admin', 20).status, 'error')
})

test('Branch Admin can read the additive transfer event and open transfer history', () => {
  const snapshot = parseNotificationSnapshot({ notifications: [transferEvent], unread_count: 1 }, 'branch_admin', 20)
  assert.equal(snapshot.status, 'loaded')
  assert.equal(notificationHref(snapshot.notifications[0], 'branch_admin'), '/staff/inventory/transfers')
})

test('transfer event rejects mismatched branch, item, decision, or staff role', () => {
  const changes = [
    { branch_id: actor },
    { inventory_item_id: actor },
    { data: { ...transferEvent.data, request_id: null } },
    { data: { ...transferEvent.data, deciding_actor_id: null } },
    { data: { ...transferEvent.data, decision: 'cancelled' } },
    { data: { ...transferEvent.data, quantity_base: 0 } },
  ]
  for (const change of changes) {
    assert.equal(parseNotificationSnapshot({ notifications: [{ ...transferEvent, ...change }],
      unread_count: 1 }, 'branch_admin', 20).status, 'error')
  }
  const superSnapshot = parseNotificationSnapshot({ notifications: [transferEvent], unread_count: 1 }, 'super_admin', 20)
  assert.equal(superSnapshot.status, 'loaded')
  assert.equal(notificationHref(superSnapshot.notifications[0], 'super_admin'), '/super-admin/inventory/transfers')
  for (const change of changes) assert.equal(parseNotificationSnapshot({ notifications: [{ ...transferEvent, ...change }],
    unread_count: 1 }, 'super_admin', 20).status, 'error')
  assert.equal(parseNotificationSnapshot({ notifications: [transferEvent], unread_count: 1 },
    'customer', 20).status, 'error')
})

test('only the original scoped demo alerts can omit inventory quantities', () => {
  for (const role of ['branch_admin', 'super_admin']) {
    const alert = {
      ...transferEvent,
      id: role === 'branch_admin' ? 'a0000000-2026-4000-8000-000000000001' : 'a0000000-2026-4000-8000-000000000002',
      event_id: 'a0000000-2026-4000-8000-000000000099',
      event_type: 'inventory_out_of_stock', title: 'DEMO: Out-of-stock alert',
      data: { swiftpress_demo_fixture: 'swiftpress-demo-preview-v1', preview_only: true, inventory_item_name: 'Paper' },
    }
    const parse = entry => parseNotificationSnapshot({ notifications: [entry], unread_count: 1 }, role, 20)
    const preview = parse(alert)
    assert.equal(preview.status, 'loaded')
    assert.equal(notificationHref(preview.notifications[0], role), null)
    assert.equal(parse({ ...alert, id: transferEvent.id }).status, 'error')
    assert.equal(parse({ ...alert, event_id: transferEvent.event_id }).status, 'error')
    assert.equal(parse({ ...alert, data: { ...alert.data, preview_only: false } }).status, 'error')
  }
})
