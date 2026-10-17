'use client'

import { useCallback, useState } from 'react'

import { readSuperInventory } from '../../app/super-admin/inventory/read-action'
import type { InventoryWorkspace } from '../../lib/super-admin/inventory-administration'
import { publishProtectedRead } from '../../lib/sync/guarded-protected-read'
import { InventoryTransferBroadcastRefresh } from '../inventory-transfer-broadcast-refresh'
import { InventoryAdministration } from './inventory-administration'

export function InventoryAdministrationLive({ accountId, branchId, page, workspace, requestKeys }: {
  accountId: string; branchId: string | null; page: number; workspace: InventoryWorkspace
  requestKeys: Record<string, { restock: string; adjustment: string }>
}) {
  const [received, setReceived] = useState({ source: workspace, current: workspace })
  const current = received.source === workspace ? received.current : workspace
  const refresh = useCallback(async (signal: AbortSignal) => {
    await publishProtectedRead(signal, () => readSuperInventory(branchId, page),
      next => setReceived({ source: workspace, current: next }))
  }, [branchId, page, workspace])
  return <InventoryTransferBroadcastRefresh accountId={accountId} role="super_admin" refresh={refresh}>
    <InventoryAdministration workspace={current} requestKeys={requestKeys} />
  </InventoryTransferBroadcastRefresh>
}
