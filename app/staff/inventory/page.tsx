import { randomUUID } from 'node:crypto'

import Link from 'next/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import {
  InventoryRestockCard,
  type BranchInventoryItem,
} from './inventory-restock-card'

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

  return (
    <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8">
      <div className="mx-auto max-w-6xl">
        <header className="rounded-2xl bg-[#123f5b] p-6 text-white sm:p-8">
          <div className="flex flex-wrap items-start justify-between gap-4">
            <div>
              <p className="text-sm font-bold uppercase tracking-[0.18em] text-blue-200">
                Assigned branch operations
              </p>
              <h1 className="mt-2 text-3xl font-bold">Inventory</h1>
              <p className="mt-2 max-w-3xl text-blue-100">
                Review current stock, record arrivals, and audit controlled balance corrections.
              </p>
            </div>
            <div className="flex flex-wrap gap-3">
              <Link
                href="/staff/inventory-transactions"
                className="rounded-lg border border-blue-200 px-4 py-3 text-sm font-semibold hover:bg-white/10"
              >
                Inventory Transactions
              </Link>
              <Link
                href="/staff/colored-print"
                className="rounded-lg border border-blue-200 px-4 py-3 text-sm font-semibold hover:bg-white/10"
              >
                Back to Orders
              </Link>
            </div>
          </div>
        </header>

        <section className="mt-7 space-y-4" aria-labelledby="inventory-heading">
          <div>
            <h2 id="inventory-heading" className="text-2xl font-bold text-[#19285f]">
              Branch inventory items
            </h2>
            <p className="mt-1 text-slate-600">
              Restocks and corrections update the balance through protected operations and append an audit transaction.
            </p>
          </div>

          {inventory.length === 0 ? (
            <p className="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-slate-600">
              No active inventory items are available for this branch.
            </p>
          ) : inventory.map((item) => (
            <InventoryRestockCard key={item.inventoryItemId} item={item} />
          ))}
        </section>
      </div>
    </main>
  )
}
