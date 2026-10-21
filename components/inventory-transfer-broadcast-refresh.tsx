'use client'

import { useState, type ReactNode } from 'react'

import { createClient } from '../lib/supabase/client'
import { inventoryTransferScope, type InventoryTransferIdentity } from '../lib/sync/inventory-transfer-scope'
import { usePrivateBroadcastRefresh } from '../lib/sync/use-private-broadcast-refresh'

/** The route's server component performs the authoritative, role-scoped read. */
export function InventoryTransferBroadcastRefresh(props: InventoryTransferIdentity & {
  refresh: (signal: AbortSignal) => Promise<void>; children: ReactNode
}) {
  const [client] = useState(createClient)
  const [readError, setReadError] = useState(false)
  const status = usePrivateBroadcastRefresh(client, inventoryTransferScope(props),
    async (signal) => { await props.refresh(signal); if (!signal.aborted) setReadError(false) },
    () => { setReadError(true) })

  if (status === 'inactive') return <p role="status">Inventory access changed. Reload this page.</p>
  return <>
    {status === 'unavailable' && <p role="status" className="sr-only">Live inventory updates are unavailable. Reload this page for current data.</p>}
    {readError && <p role="alert" className="mx-4 rounded-lg bg-amber-50 p-3 text-sm text-amber-900">Live update failed. Reload this page for current data.</p>}
    {props.children}
  </>
}
