import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import test from 'node:test'

import type { inventoryTransferScope as ScopeFactory } from './inventory-transfer-scope'
import type { authorizedPrivateTopics as TopicsFactory, privateBroadcastScopeKey as KeyFactory } from './private-broadcast'

const { inventoryTransferScope } = await import('./inventory-transfer-scope' + '.ts') as { inventoryTransferScope: typeof ScopeFactory }
const { authorizedPrivateTopics, privateBroadcastScopeKey } = await import('./private-broadcast' + '.ts') as {
  authorizedPrivateTopics: typeof TopicsFactory
  privateBroadcastScopeKey: typeof KeyFactory
}

const account = '7654b6ad-967d-40a5-bcbf-8d369d7fa45b'
const branchA = '00000000-0000-4000-8000-000000303010'
const branchB = '00000000-0000-4000-8000-000000304010'

test('Branch Admin joins only its assigned branch; absent or invalid scope cannot join', () => {
  const own = inventoryTransferScope({ accountId: account, role: 'branch_admin', branchId: branchA })
  assert.deepEqual(authorizedPrivateTopics(own), [`swiftpress:branch:${branchA}`])
  assert.equal(inventoryTransferScope({ accountId: account, role: 'branch_admin' }), null)
  assert.deepEqual(authorizedPrivateTopics(inventoryTransferScope({ accountId: account, role: 'branch_admin', branchId: 'other' })), [])
  const changed = inventoryTransferScope({ accountId: account, role: 'branch_admin', branchId: branchB })
  assert.notEqual(privateBroadcastScopeKey(own), privateBroadcastScopeKey(changed))
})

test('Super Admin uses only the approved global invalidation topic', () => {
  const scope = inventoryTransferScope({ accountId: account, role: 'super_admin', branchId: branchA })
  assert.deepEqual(authorizedPrivateTopics(scope), ['swiftpress:super'])
  assert.equal(scope?.branchId, null)
  assert.notEqual(privateBroadcastScopeKey(scope), privateBroadcastScopeKey(inventoryTransferScope({
    accountId: branchB, role: 'super_admin',
  })))
})

test('active routes pass authenticated identity into the corresponding scoped live view', () => {
  const routes = [
    ['app/staff/inventory/page.tsx', 'BranchInventoryLive'],
    ['app/staff/inventory/transfers/page.tsx', 'InventoryTransferLive'],
    ['app/super-admin/inventory/page.tsx', 'InventoryAdministrationLive'],
    ['app/super-admin/inventory/transfers/page.tsx', 'InventoryTransferLive'],
  ]
  for (const [route, component] of routes) {
    const source = readFileSync(join(process.cwd(), route), 'utf8')
    assert.equal((source.match(new RegExp(`<${component}\\b`, 'g')) ?? []).length, 1, route)
    assert.match(source, /accountId=\{claims\.claims\.sub\}/, route)
  }
})
