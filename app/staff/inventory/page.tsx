import { randomUUID } from 'node:crypto'

import Link from 'next/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import {
  type BranchInventoryItem,
} from './inventory-restock-card'
import { InventoryList } from './inventory-list'

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null
}

function parseNumber(value: unknown) {
  const parsed = typeof value === 'number' ? value : Number(value)
  return Number.isFinite(parsed) ? parsed : null
}

function parseInventory(value: unknown): BranchInventoryItem[] {
  if (!Array.isArray(value)) return []

  return value.flatMap((entry) => {
    if (!isRecord(entry)) return []

    const quantityOnHand = parseNumber(entry.quantity_on_hand)
    const minimumThreshold = parseNumber(entry.minimum_threshold)
    const unitsPerReportingUnit = parseNumber(entry.units_per_reporting_unit)

    if (
      typeof entry.inventory_item_id !== 'string'
      || typeof entry.code !== 'string'
      || typeof entry.display_name !== 'string'
      || typeof entry.category !== 'string'
      || typeof entry.base_unit !== 'string'
      || (entry.reporting_unit !== null && typeof entry.reporting_unit !== 'string')
      || quantityOnHand === null
      || minimumThreshold === null
      || unitsPerReportingUnit === null
    ) {
      return []
    }

    return [{
      inventoryItemId: entry.inventory_item_id,
      code: entry.code,
      displayName: entry.display_name,
      category: entry.category,
      baseUnit: entry.base_unit,
      reportingUnit: entry.reporting_unit,
      unitsPerReportingUnit,
      quantityOnHand,
      minimumThreshold,
      restockIdempotencyKey: randomUUID(),
      adjustmentIdempotencyKey: randomUUID(),
    }]
  })
}

export default async function BranchInventoryPage() {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_inventory')

  if (error) {
    throw new Error('SwiftPress could not load assigned-branch inventory.')
  }

  const inventory = parseInventory(data)
  const inventorySummary = {
    total: inventory.length,
    lowStock: inventory.filter((item) => item.quantityOnHand > 0 && item.quantityOnHand <= item.minimumThreshold).length,
    outOfStock: inventory.filter((item) => item.quantityOnHand === 0).length,
  }

  return (
    <main className="min-h-screen min-w-0 bg-slate-50 px-4 py-8 sm:px-6 lg:px-8 lg:py-10">
      <div className="mx-auto min-w-0 max-w-[90rem]">
        <header className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
          <div><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Inventory</h1><p className="mt-2 text-slate-600">Manage stock levels, restocks, and controlled adjustments.</p></div>
          <Link href="/staff/inventory-transactions" className="inline-flex min-h-11 shrink-0 items-center justify-center gap-2 self-start rounded-lg border border-teal-200 bg-teal-50/70 px-4 text-sm font-semibold text-[#123f5b] outline-none transition hover:border-teal-300 hover:bg-teal-100/70 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 sm:self-auto"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-[18px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><rect x="4" y="3" width="16" height="18" rx="2"/><path d="M8 8h8M8 12h8M8 16h5"/></svg>View Inventory Transactions</Link>
        </header>

        <section aria-label="Inventory overview" className="mt-6 grid gap-3 sm:grid-cols-3">{[
          { label: 'Total Items', value: inventorySummary.total, style: 'border-blue-100 bg-blue-50/60 text-blue-800' },
          { label: 'Low Stock', value: inventorySummary.lowStock, style: 'border-amber-200 bg-amber-50/70 text-amber-900' },
          { label: 'Out of Stock', value: inventorySummary.outOfStock, style: 'border-red-200 bg-red-50/70 text-red-900' },
        ].map((item) => <article key={item.label} className={`rounded-xl border p-4 ${item.style}`}><h2 className="text-xs font-bold uppercase tracking-wide">{item.label}</h2><p className="mt-2 text-3xl font-extrabold tabular-nums">{item.value}</p></article>)}</section>

        <section className="mt-8 space-y-4" aria-labelledby="inventory-heading">
          <h2 id="inventory-heading" className="text-2xl font-bold text-[#19285f]">Inventory Items</h2>

          {inventory.length === 0 ? (
            <p className="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-slate-600">
              No active inventory items are available for this branch.
            </p>
          ) : <InventoryList items={inventory} />}
        </section>
      </div>
    </main>
  )
}
