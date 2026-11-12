'use client'

import { useCallback, useState } from 'react'

import { readBranchTransfers } from '../app/staff/inventory/transfers/actions'
import { readSuperTransfers } from '../app/super-admin/inventory/transfers/actions'
import { publishProtectedRead } from '../lib/sync/guarded-protected-read'
import { InventoryTransferBroadcastRefresh } from './inventory-transfer-broadcast-refresh'
import { InventoryTransferWorkspace, type Catalog, type Transfer } from './inventory-transfer-workspace'

type Props = {
  role: 'branch' | 'super'; accountId: string; branchId?: string
  transfers: Transfer[]; catalog: Catalog; requestKey?: string; operationKeys: Record<string, string>
}

export function InventoryTransferLive(props: Props) {
  const [received, setReceived] = useState(() => ({ source: props.transfers, data: { transfers: props.transfers, catalog: props.catalog } }))
  const [localKeys, setLocalKeys] = useState(() => ({ source: props.operationKeys, keys: props.operationKeys }))
  const data = received.source === props.transfers ? received.data : { transfers: props.transfers, catalog: props.catalog }
  const keys = localKeys.source === props.operationKeys ? localKeys.keys : props.operationKeys
  const refresh = useCallback(async (signal: AbortSignal) => {
    await publishProtectedRead(signal,
      props.role === 'branch' ? readBranchTransfers : readSuperTransfers,
      next => {
        setReceived({ source: props.transfers, data: next })
        setLocalKeys(previous => {
          const updated = { ...(previous.source === props.operationKeys ? previous.keys : props.operationKeys) }
          for (const transfer of next.transfers) for (const operation of ['cancel', 'decide', 'receipt', 'discrepancy', 'return']) {
            const key = `${transfer.id}:${operation}`
            updated[key] ??= crypto.randomUUID()
          }
          return { source: props.operationKeys, keys: updated }
        })
      })
  }, [props.role, props.transfers, props.operationKeys])
  return <InventoryTransferBroadcastRefresh accountId={props.accountId} role={props.role === 'branch' ? 'branch_admin' : 'super_admin'} branchId={props.branchId} refresh={refresh}>
    <InventoryTransferWorkspace role={props.role} branchId={props.branchId} transfers={data.transfers}
      catalog={data.catalog} requestKey={props.requestKey} operationKeys={keys} />
  </InventoryTransferBroadcastRefresh>
}
