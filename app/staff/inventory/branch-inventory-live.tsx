'use client'

import { useCallback, useState } from 'react'

import { InventoryTransferBroadcastRefresh } from '../../../components/inventory-transfer-broadcast-refresh'
import { publishProtectedRead } from '../../../lib/sync/guarded-protected-read'
import { readBranchInventory } from './read-action'
import { InventoryList } from './inventory-list'
import type { BranchInventoryItem } from './inventory-restock-card'

export function BranchInventoryLive({ accountId, branchId, initial }: {
  accountId: string; branchId: string; initial: BranchInventoryItem[]
}) {
  const [received, setReceived] = useState({ source: initial, items: initial })
  const items = received.source === initial ? received.items : initial
  const refresh = useCallback(async (signal: AbortSignal) => {
    await publishProtectedRead(signal, readBranchInventory,
      next => setReceived({ source: initial, items: next }))
  }, [initial])
  const summary = {
    total: items.length,
    lowStock: items.filter(item => item.quantityOnHand > 0 && item.quantityOnHand <= item.minimumThreshold).length,
    outOfStock: items.filter(item => item.quantityOnHand === 0).length,
  }
  return <>
    <InventoryTransferBroadcastRefresh accountId={accountId} role="branch_admin" branchId={branchId} refresh={refresh}>
    <section aria-label="Inventory overview" className="mt-6 grid gap-3 sm:grid-cols-3">{[
      { label: 'Total Items', value: summary.total, style: 'border-blue-100 bg-blue-50/60 text-blue-800' },
      { label: 'Low Stock', value: summary.lowStock, style: 'border-amber-200 bg-amber-50/70 text-amber-900' },
      { label: 'Out of Stock', value: summary.outOfStock, style: 'border-red-200 bg-red-50/70 text-red-900' },
    ].map(item => <article key={item.label} className={`rounded-xl border p-4 ${item.style}`}><h2 className="text-xs font-bold uppercase tracking-wide">{item.label}</h2><p className="mt-2 text-3xl font-extrabold tabular-nums">{item.value}</p></article>)}</section>
    <section className="mt-8 space-y-4" aria-labelledby="inventory-heading">
      <h2 id="inventory-heading" className="text-2xl font-bold text-[#19285f]">Inventory Items</h2>
      {items.length === 0 ? <p className="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-slate-600">No active inventory items are available for this branch.</p> : <InventoryList items={items} />}
    </section>
    </InventoryTransferBroadcastRefresh>
  </>
}
