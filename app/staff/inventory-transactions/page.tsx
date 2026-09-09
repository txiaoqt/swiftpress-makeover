import Link from 'next/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import {
  formatStaffDate,
  getBranchAdminContext,
  normalizePage,
} from '../../../lib/staff/branch-admin-workspace'

type SearchParams = Promise<Record<string, string | string[] | undefined>>
type JsonRecord = Record<string, unknown>
type TransactionType = 'automatic_deduction' | 'manual_restock' | 'manual_adjustment'
type InventoryTransaction = {
  id: number
  inventoryItemId: string
  itemDisplayName: string
  itemCode: string
  baseUnit: string
  transactionType: TransactionType
  quantityDelta: number
  quantityBefore: number
  quantityAfter: number
  actorSource: 'Release engine' | 'Branch Admin'
  orderId: string | null
  releaseRecordId: number | null
  reason: string | null
  createdAt: string
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

const transactionLabels: Record<TransactionType, string> = {
  automatic_deduction: 'Automatic Deduction',
  manual_restock: 'Manual Restock',
  manual_adjustment: 'Manual Adjustment',
}

function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function parseNumber(value: unknown) {
  const parsed = typeof value === 'number' ? value : Number(value)
  return Number.isFinite(parsed) ? parsed : null
}

function parseTransactions(value: unknown) {
  if (
    !isRecord(value)
    || !Array.isArray(value.items)
    || !Number.isSafeInteger(value.total_count)
    || (value.total_count as number) < 0
    || !Number.isSafeInteger(value.current_page)
    || (value.current_page as number) < 1
    || value.page_size !== 25
    || !Number.isSafeInteger(value.total_pages)
    || (value.total_pages as number) < 0
  ) {
    return null
  }

  const items = value.items.map((row): InventoryTransaction | null => {
    if (!isRecord(row)) return null

    const quantityDelta = parseNumber(row.quantity_delta)
    const quantityBefore = parseNumber(row.quantity_before)
    const quantityAfter = parseNumber(row.quantity_after)
    const releaseRecordId = row.release_record_id === null
      ? null
      : parseNumber(row.release_record_id)

    if (
      typeof row.id !== 'number'
      || !Number.isSafeInteger(row.id)
      || typeof row.inventory_item_id !== 'string'
      || !uuidPattern.test(row.inventory_item_id)
      || typeof row.item_display_name !== 'string'
      || typeof row.item_code !== 'string'
      || typeof row.base_unit !== 'string'
      || (row.transaction_type !== 'automatic_deduction'
        && row.transaction_type !== 'manual_restock'
        && row.transaction_type !== 'manual_adjustment')
      || quantityDelta === null
      || quantityDelta === 0
      || quantityBefore === null
      || quantityBefore < 0
      || quantityAfter === null
      || quantityAfter < 0
      || Math.abs((quantityBefore + quantityDelta) - quantityAfter) > 0.00001
      || (row.actor_source !== 'Release engine' && row.actor_source !== 'Branch Admin')
      || (row.order_id !== null
        && (typeof row.order_id !== 'string' || !uuidPattern.test(row.order_id)))
      || (releaseRecordId !== null && !Number.isSafeInteger(releaseRecordId))
      || (row.reason !== null && typeof row.reason !== 'string')
      || typeof row.created_at !== 'string'
      || !Number.isFinite(Date.parse(row.created_at))
    ) {
      return null
    }

    return {
      id: row.id,
      inventoryItemId: row.inventory_item_id,
      itemDisplayName: row.item_display_name,
      itemCode: row.item_code,
      baseUnit: row.base_unit,
      transactionType: row.transaction_type,
      quantityDelta,
      quantityBefore,
      quantityAfter,
      actorSource: row.actor_source,
      orderId: row.order_id,
      releaseRecordId,
      reason: row.reason,
      createdAt: row.created_at,
    }
  })

  if (items.some((item) => item === null)) return null

  return {
    items: items as InventoryTransaction[],
    totalCount: value.total_count as number,
    currentPage: value.current_page as number,
    totalPages: value.total_pages as number,
  }
}

function formatQuantity(value: number, showPositiveSign = false) {
  const formatted = new Intl.NumberFormat('en-PH', {
    maximumFractionDigits: 4,
  }).format(value)

  return showPositiveSign && value > 0 ? `+${formatted}` : formatted
}

function readableUnit(value: string) {
  return value.replaceAll('_', ' ')
}

export default async function InventoryTransactionsPage({
  searchParams,
}: {
  searchParams: SearchParams
}) {
  const page = normalizePage((await searchParams).page)
  const [{ supabase }, context] = await Promise.all([
    requireBranchAdmin(),
    getBranchAdminContext(),
  ])
  const { data, error } = await supabase.rpc('get_branch_inventory_transactions', {
    p_page: page,
  })
  const transactions = error ? null : parseTransactions(data)

  if (!transactions) {
    throw new Error('SwiftPress could not load Inventory Transactions.')
  }

  return (
    <main className="px-4 py-8 sm:px-6 lg:px-8 lg:py-10">
      <div className="mx-auto max-w-7xl">
        <header>
          <p className="text-sm font-bold uppercase tracking-[0.15em] text-teal-700">
            {context.branch.name}
          </p>
          <h1 className="mt-2 text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">
            Inventory Transactions
          </h1>
          <p className="mt-2 text-slate-600">
            Read-only stock movement history for your assigned branch.
          </p>
        </header>

        <section
          className="mt-7 overflow-hidden rounded-2xl border border-[#123f5b] bg-slate-100 p-3 shadow-sm sm:p-5"
          aria-labelledby="inventory-transactions-heading"
        >
          <div className="mb-4 flex flex-wrap items-end justify-between gap-3">
            <div>
              <h2 id="inventory-transactions-heading" className="text-xl font-extrabold text-[#19285f]">
                Movement ledger
              </h2>
              <p className="mt-1 text-sm text-slate-500">
                {transactions.totalCount} transaction{transactions.totalCount === 1 ? '' : 's'} · newest first
              </p>
            </div>
            <p className="rounded-full bg-white px-3 py-1 text-xs font-bold text-slate-600">
              25 per page
            </p>
          </div>

          <div className="max-h-[38rem] overflow-auto rounded-xl border border-slate-200 bg-white">
            <table className="w-full min-w-[82rem] text-left">
              <thead className="sticky top-0 z-10 bg-[#243b81] text-white">
                <tr>
                  <th className="px-4 py-3">Timestamp</th>
                  <th className="px-4 py-3">Inventory Item</th>
                  <th className="px-4 py-3">Transaction Type</th>
                  <th className="px-4 py-3">Change</th>
                  <th className="px-4 py-3">Before</th>
                  <th className="px-4 py-3">After</th>
                  <th className="px-4 py-3">Actor / Source</th>
                  <th className="px-4 py-3">Related Order / Release</th>
                  <th className="px-4 py-3">Reason</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-200">
                {transactions.items.length ? transactions.items.map((transaction) => (
                  <tr key={transaction.id} className="hover:bg-slate-50">
                    <td className="whitespace-nowrap px-4 py-4">
                      {formatStaffDate(transaction.createdAt)}
                    </td>
                    <td className="px-4 py-4">
                      <p className="font-bold text-slate-900">{transaction.itemDisplayName}</p>
                      <p className="mt-1 text-xs text-slate-500">
                        {transaction.itemCode.replaceAll('_', ' ')} · {readableUnit(transaction.baseUnit)}
                      </p>
                    </td>
                    <td className="px-4 py-4 font-semibold">
                      {transactionLabels[transaction.transactionType]}
                    </td>
                    <td className={`px-4 py-4 font-mono font-bold ${
                      transaction.quantityDelta > 0 ? 'text-emerald-700' : 'text-red-700'
                    }`}>
                      {formatQuantity(transaction.quantityDelta, true)}
                    </td>
                    <td className="px-4 py-4 font-mono">
                      {formatQuantity(transaction.quantityBefore)}
                    </td>
                    <td className="px-4 py-4 font-mono font-bold">
                      {formatQuantity(transaction.quantityAfter)}
                    </td>
                    <td className="px-4 py-4">{transaction.actorSource}</td>
                    <td className="px-4 py-4">
                      {transaction.orderId ? (
                        <Link
                          href={`/staff/orders/${transaction.orderId}`}
                          className="font-bold text-blue-700 hover:underline"
                        >
                          View order
                        </Link>
                      ) : '—'}
                      {transaction.releaseRecordId !== null ? (
                        <p className="mt-1 text-xs text-slate-500">
                          Release #{transaction.releaseRecordId}
                        </p>
                      ) : null}
                    </td>
                    <td className="max-w-xs px-4 py-4 text-slate-700">
                      {transaction.reason ?? '—'}
                    </td>
                  </tr>
                )) : (
                  <tr>
                    <td colSpan={9} className="px-6 py-12 text-center text-slate-500">
                      No inventory transactions are available for this branch.
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>

          {transactions.totalPages > 1 ? (
            <nav aria-label="Inventory transaction pages" className="mt-5 flex items-center justify-between">
              <Link
                aria-disabled={transactions.currentPage <= 1}
                href={`/staff/inventory-transactions?page=${Math.max(1, transactions.currentPage - 1)}`}
                className={`rounded-lg border bg-white px-4 py-2 text-sm font-bold ${
                  transactions.currentPage <= 1 ? 'pointer-events-none opacity-40' : 'hover:bg-slate-50'
                }`}
              >
                Previous
              </Link>
              <span className="text-sm font-semibold text-slate-600">
                Page {transactions.currentPage} of {transactions.totalPages}
              </span>
              <Link
                aria-disabled={transactions.currentPage >= transactions.totalPages}
                href={`/staff/inventory-transactions?page=${Math.min(transactions.totalPages, transactions.currentPage + 1)}`}
                className={`rounded-lg border bg-white px-4 py-2 text-sm font-bold ${
                  transactions.currentPage >= transactions.totalPages
                    ? 'pointer-events-none opacity-40'
                    : 'hover:bg-slate-50'
                }`}
              >
                Next
              </Link>
            </nav>
          ) : null}
        </section>

        <p className="mt-4 text-sm text-slate-500">
          Inventory transactions are append-only. Corrections create a new Manual Adjustment entry.
        </p>
      </div>
    </main>
  )
}
