import type { PrivateBroadcastScope } from './private-broadcast'

export type InventoryTransferIdentity = {
  accountId: string
  role: 'branch_admin' | 'super_admin'
  branchId?: string
}

export function inventoryTransferScope({ accountId, role, branchId }: InventoryTransferIdentity): PrivateBroadcastScope | null {
  if (role === 'branch_admin' && !branchId) return null
  return {
    accountId,
    authRole: 'authenticated',
    profileRole: role,
    profileActive: true,
    branchId: role === 'branch_admin' ? branchId! : null,
    branchActive: role === 'branch_admin',
    topics: [role === 'branch_admin' ? `swiftpress:branch:${branchId}` : 'swiftpress:super'],
  }
}
