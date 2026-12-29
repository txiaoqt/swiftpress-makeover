import Link from '@/web/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import {
  formatStaffDate,
  normalizePage,
} from '../../../lib/staff/branch-admin-workspace'

type SearchParams = Promise<Record<string, string | string[] | undefined>>
type JsonRecord = Record<string, unknown>
type TransactionType = 'automatic_deduction' | 'manual_restock' | 'manual_adjustment' | 'system_adjustment'
  | 'transfer_dispatch' | 'transfer_receipt' | 'transfer_return'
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
  actorSource: 'Release engine' | 'Branch Admin' | 'Super Admin' | 'System'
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
  system_adjustment: 'System Adjustment',
  transfer_dispatch: 'Interbranch Dispatch',
  transfer_receipt: 'Interbranch Receipt',
  transfer_return: 'Interbranch Return',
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
        && row.transaction_type !== 'manual_adjustment' && row.transaction_type !== 'system_adjustment'
        && row.transaction_type !== 'transfer_dispatch' && row.transaction_type !== 'transfer_receipt'
        && row.transaction_type !== 'transfer_return')
      || quantityDelta === null
      || quantityDelta === 0
      || quantityBefore === null
      || quantityBefore < 0
      || quantityAfter === null
      || quantityAfter < 0
      || Math.abs((quantityBefore + quantityDelta) - quantityAfter) > 0.00001
      || (row.actor_source !== 'Release engine' && row.actor_source !== 'Branch Admin'
        && row.actor_source !== 'Super Admin' && row.actor_source !== 'System')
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
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_inventory_transactions', {
    p_page: page,
  })
  const transactions = error ? null : parseTransactions(data)

  if (!transactions) {
    throw new Error('SwiftPress could not load Inventory Transactions.')
  }

  return (
    <main className="min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10">
      <div className="mx-auto min-w-0 max-w-[90rem]">
        <header>
          <h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">
            Inventory Transactions
          </h1>
          <p className="mt-2 text-slate-600">
            Read-only stock movement history for your assigned branch.
          </p>
        </header>

        <section
          className="mt-7 overflow-hidden rounded-xl border border-slate-200 bg-white"
          aria-labelledby="inventory-transactions-heading"
        >
          <div className="flex flex-wrap items-end justify-between gap-3 border-b border-slate-200 px-4 py-6 sm:px-6">
            <div>
              <h2 id="inventory-transactions-heading" className="text-xl font-extrabold text-[#19285f]">
                Movement ledger
              </h2>
              <p className="mt-1 text-sm text-slate-500">
                {transactions.totalCount} transaction{transactions.totalCount === 1 ? '' : 's'} · newest first
              </p>
            </div>
            <p className="rounded-full bg-slate-100 px-3 py-1.5 text-xs font-semibold text-slate-700">
              25 per page
            </p>
          </div>

          <div className="overflow-x-auto">
            <table className="w-full min-w-[72rem] table-fixed text-left text-sm">
              <colgroup>
                <col className="w-[12%]" />
                <col className="w-[17%]" />
                <col className="w-[12%]" />
                <col className="w-[7%]" />
                <col className="w-[7%]" />
                <col className="w-[7%]" />
                <col className="w-[10%]" />
                <col className="w-[13%]" />
                <col className="w-[15%]" />
              </colgroup>
              <thead className="border-b border-slate-200 bg-slate-100/80 text-[#19285f]">
                <tr>
                  <th className="px-4 py-3.5 font-semibold sm:pl-6">Timestamp</th>
                  <th className="px-4 py-3.5 font-semibold">Inventory Item</th>
                  <th className="whitespace-nowrap px-4 py-3.5 font-semibold">Transaction Type</th>
                  <th className="px-3 py-3.5 text-right font-semibold">Change</th>
                  <th className="px-3 py-3.5 text-right font-semibold">Before</th>
                  <th className="px-3 py-3.5 text-right font-semibold">After</th>
                  <th className="whitespace-nowrap px-4 py-3.5 font-semibold">Actor / Source</th>
                  <th className="px-4 py-3.5 font-semibold">Related Order / Release</th>
                  <th className="px-4 py-3.5 font-semibold sm:pr-6">Reason</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-200">
                {transactions.items.length ? transactions.items.map((transaction) => (
                  <tr key={transaction.id} className="transition-colors hover:bg-slate-50/80">
                    <td className="break-words px-3 py-3.5 text-slate-600 sm:pl-6">
                      {formatStaffDate(transaction.createdAt)}
                    </td>
                    <td className="break-words px-3 py-3.5">
                      <p className="font-bold text-slate-900">{transaction.itemDisplayName}</p>
                      <p className="mt-1 text-xs text-slate-500">
                        {transaction.itemCode.replaceAll('_', ' ')} · {readableUnit(transaction.baseUnit)}
                      </p>
                    </td>
                    <td className="break-words px-3 py-3.5 font-semibold">
                      {transactionLabels[transaction.transactionType]}
                    </td>
                    <td className={`whitespace-nowrap px-2 py-3.5 text-right font-mono font-bold ${
                      transaction.quantityDelta > 0 ? 'text-emerald-700' : 'text-red-700'
                    }`}>
                      {formatQuantity(transaction.quantityDelta, true)}
                    </td>
                    <td className="whitespace-nowrap px-2 py-3.5 text-right font-mono">
                      {formatQuantity(transaction.quantityBefore)}
                    </td>
                    <td className="whitespace-nowrap px-2 py-3.5 text-right font-mono font-bold">
                      {formatQuantity(transaction.quantityAfter)}
                    </td>
                    <td className="break-words px-3 py-3.5">{transaction.actorSource}</td>
                    <td className="break-words px-3 py-3.5">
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
                    <td className="break-words px-3 py-3.5 text-slate-700 sm:pr-6">
                      {transaction.reason ?? '—'}
                    </td>
                  </tr>
                )) : (
                  <tr>
                    <td colSpan={9} className="px-6 py-16 text-center">
                      <p className="font-semibold text-slate-700">No inventory transactions are available for this branch.</p>
                      <p className="mt-1 text-sm text-slate-500">Transactions will appear here once stock movements are recorded for this branch.</p>
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>

          <div className="mx-4 my-5 rounded-lg border border-amber-200 bg-amber-50/70 px-4 py-3.5 text-sm text-slate-700 sm:mx-6">
            Inventory transactions are append-only. Corrections create a new Manual Adjustment entry.
          </div>

          {transactions.totalPages > 1 ? (
            <nav aria-label="Inventory transaction pages" className="flex items-center justify-between border-t border-slate-200 px-4 py-4 sm:px-6">
              {transactions.currentPage <= 1 ? (
                <span aria-disabled="true" className="rounded-lg border bg-white px-4 py-2 text-sm font-bold opacity-40">
                  Previous
                </span>
              ) : (
                <Link href={`/staff/inventory-transactions?page=${transactions.currentPage - 1}`} className="rounded-lg border bg-white px-4 py-2 text-sm font-bold hover:bg-slate-50">
                  Previous
                </Link>
              )}
              <span className="text-sm font-semibold text-slate-600">
                Page {transactions.currentPage} of {transactions.totalPages}
              </span>
              {transactions.currentPage >= transactions.totalPages ? (
                <span aria-disabled="true" className="rounded-lg border bg-white px-4 py-2 text-sm font-bold opacity-40">
                  Next
                </span>
              ) : (
                <Link href={`/staff/inventory-transactions?page=${transactions.currentPage + 1}`} className="rounded-lg border bg-white px-4 py-2 text-sm font-bold hover:bg-slate-50">
                  Next
                </Link>
              )}
            </nav>
          ) : null}
        </section>
      </div>
    </main>
  )
}
