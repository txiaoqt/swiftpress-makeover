'use client'

import { useMemo, useState } from 'react'

import type { SuperAdminReport } from '../../lib/super-admin/reporting-and-export'
import { PaginationControls } from './pagination-controls'
import { StatusBadge } from './status-badge'

type DailySale = SuperAdminReport['daily_sales'][number]
type InventoryRow = SuperAdminReport['inventory_status'][number]
type StockStatus = InventoryRow['stock_status']

const money = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const PAGE_SIZE = 10

function unit(value: string): string {
  return value.replaceAll('_', ' ')
}

function Chevron() {
  return <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-3 flex items-center text-slate-500"><svg viewBox="0 0 20 20" fill="currentColor" className="size-4"><path fillRule="evenodd" d="M5.22 7.22a.75.75 0 0 1 1.06 0L10 10.94l3.72-3.72a.75.75 0 1 1 1.06 1.06l-4.25 4.25a.75.75 0 0 1-1.06 0L5.22 8.28a.75.75 0 0 1 0-1.06Z" clipRule="evenodd" /></svg></span>
}

function StockBadge({ value }: { value: StockStatus }) {
  const label = value === 'in_stock' ? 'In Stock' : value === 'low_stock' ? 'Low Stock' : 'Out of Stock'
  return <StatusBadge tone={value === 'in_stock' ? 'emerald' : value === 'low_stock' ? 'amber' : 'red'}>{label}</StatusBadge>
}

export function DailySalesTable({ rows, collectionTitle, paymentTitle, financialAvailable }: { rows: DailySale[]; collectionTitle: string; paymentTitle: string; financialAvailable: boolean }) {
  const [page, setPage] = useState(1)
  const currentPage = Math.min(page, Math.max(1, Math.ceil(rows.length / PAGE_SIZE)))
  const visible = rows.slice((currentPage - 1) * PAGE_SIZE, currentPage * PAGE_SIZE)
  if (!rows.length) return <p className="rounded-lg bg-slate-50 px-4 py-3 text-sm text-slate-600">No sales activity was recorded for this period.</p>
  return <><div className="overflow-x-auto rounded-lg border border-slate-200"><table className="min-w-full divide-y divide-slate-200 text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500"><tr><th className="px-4 py-3 font-semibold">Date</th><th className="px-4 py-3 text-right font-semibold">Orders Received</th><th className="px-4 py-3 text-right font-semibold">{paymentTitle}</th><th className="px-4 py-3 text-right font-semibold">{collectionTitle}</th></tr></thead><tbody className="divide-y divide-slate-100">{visible.map(row => <tr key={row.date}><td className="whitespace-nowrap px-4 py-3 font-medium text-slate-800">{row.date}</td><td className="px-4 py-3 text-right tabular-nums text-slate-700">{row.orders_received}</td><td className="px-4 py-3 text-right tabular-nums text-slate-700">{financialAvailable ? row.successful_payments : 'Temporarily unavailable'}</td><td className="whitespace-nowrap px-4 py-3 text-right font-medium tabular-nums text-slate-800">{financialAvailable ? money.format(row.collected_revenue) : 'Temporarily unavailable'}</td></tr>)}</tbody></table></div><PaginationControls page={currentPage} pageSize={PAGE_SIZE} total={rows.length} label="Daily sales" onChange={setPage} /></>
}

export function InventoryStatusTable({ rows }: { rows: InventoryRow[] }) {
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState<'all' | StockStatus>('all')
  const [page, setPage] = useState(1)
  const filtered = useMemo(() => {
    const query = search.trim().toLocaleLowerCase()
    return rows.filter(row => (status === 'all' || row.stock_status === status) && (!query || row.item_display_name.toLocaleLowerCase().includes(query) || row.branch_name.toLocaleLowerCase().includes(query)))
  }, [rows, search, status])
  const currentPage = Math.min(page, Math.max(1, Math.ceil(filtered.length / PAGE_SIZE)))
  const visible = filtered.slice((currentPage - 1) * PAGE_SIZE, currentPage * PAGE_SIZE)
  const updateSearch = (value: string) => { setSearch(value); setPage(1) }
  const updateStatus = (value: 'all' | StockStatus) => { setStatus(value); setPage(1) }

  if (!rows.length) return <p className="rounded-lg bg-slate-50 px-4 py-3 text-sm text-slate-600">No active inventory items are available for this scope.</p>
  return <><div className="mb-4 flex flex-col gap-3 sm:flex-row sm:items-end"><label className="min-w-0 flex-1 text-sm font-semibold text-slate-700">Search inventory<input type="search" value={search} onChange={event => updateSearch(event.target.value)} placeholder="Search item or branch" className="mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-slate-900 outline-none focus-visible:ring-2 focus-visible:ring-teal-700" /></label><label className="text-sm font-semibold text-slate-700 sm:w-52">Status<span className="relative mt-1 block"><select value={status} onChange={event => updateStatus(event.target.value as 'all' | StockStatus)} className="min-h-11 w-full appearance-none rounded-lg border border-slate-300 bg-white px-3 pr-10 text-slate-900 outline-none focus-visible:ring-2 focus-visible:ring-teal-700"><option value="all">All Statuses</option><option value="in_stock">In Stock</option><option value="low_stock">Low Stock</option><option value="out_of_stock">Out of Stock</option></select><Chevron /></span></label></div>
    {!filtered.length ? <p className="rounded-lg bg-slate-50 px-4 py-3 text-sm text-slate-600">No inventory items match the selected criteria.</p> : <><div className="overflow-x-auto rounded-lg border border-slate-200"><table className="min-w-full divide-y divide-slate-200 text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500"><tr><th className="px-4 py-3 font-semibold">Branch</th><th className="px-4 py-3 font-semibold">Item</th><th className="px-4 py-3 text-right font-semibold">On Hand</th><th className="px-4 py-3 text-right font-semibold">Minimum</th><th className="px-4 py-3 font-semibold">Status</th></tr></thead><tbody className="divide-y divide-slate-100">{visible.map(row => <tr key={`${row.branch_id}:${row.item_code}`}><td className="px-4 py-3 text-slate-700">{row.branch_name}</td><td className="px-4 py-3 font-medium text-slate-800">{row.item_display_name}</td><td className="whitespace-nowrap px-4 py-3 text-right tabular-nums text-slate-700">{quantity.format(row.quantity_on_hand)} {unit(row.base_unit)}</td><td className="whitespace-nowrap px-4 py-3 text-right tabular-nums text-slate-700">{quantity.format(row.minimum_threshold)} {unit(row.base_unit)}</td><td className="px-4 py-3"><StockBadge value={row.stock_status} /></td></tr>)}</tbody></table></div><PaginationControls page={currentPage} pageSize={PAGE_SIZE} total={filtered.length} label="Inventory status" onChange={setPage} /></>}</>
}
