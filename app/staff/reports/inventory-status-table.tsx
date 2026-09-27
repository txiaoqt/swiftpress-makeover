'use client'

import { useMemo, useState } from 'react'

type StockStatus = 'out_of_stock' | 'low_stock' | 'in_stock'
type SortKey = 'item' | 'unit' | 'quantity' | 'threshold' | 'status'
type SortDirection = 'ascending' | 'descending'

export type InventoryStatusRow = { itemCode: string; itemDisplayName: string; baseUnit: string; reportingUnit: string | null; quantityOnHand: number; minimumThreshold: number; stockStatus: StockStatus }

const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const statusOrder: Record<StockStatus, number> = { out_of_stock: 0, low_stock: 1, in_stock: 2 }
const displayUnit = (value: string) => value.replaceAll('_', ' ')
const unitLabel = (item: InventoryStatusRow) => `${displayUnit(item.baseUnit)}${item.reportingUnit ? ` / ${displayUnit(item.reportingUnit)}` : ''}`
const stockLabel = (value: StockStatus) => value === 'out_of_stock' ? 'Out of Stock' : value === 'low_stock' ? 'Low Stock' : 'In Stock'

export default function InventoryStatusTable({ rows }: { rows: InventoryStatusRow[] }) {
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState<'all' | StockStatus>('all')
  const [sortKey, setSortKey] = useState<SortKey>('item')
  const [sortDirection, setSortDirection] = useState<SortDirection>('ascending')

  const visibleRows = useMemo(() => {
    const term = search.trim().toLocaleLowerCase('en-PH')
    const filtered = rows.filter((item) => (status === 'all' || item.stockStatus === status) && (!term || item.itemDisplayName.toLocaleLowerCase('en-PH').includes(term) || unitLabel(item).toLocaleLowerCase('en-PH').includes(term)))
    return [...filtered].sort((a, b) => {
      let comparison = sortKey === 'item' ? a.itemDisplayName.localeCompare(b.itemDisplayName, 'en-PH')
        : sortKey === 'unit' ? unitLabel(a).localeCompare(unitLabel(b), 'en-PH')
        : sortKey === 'quantity' ? a.quantityOnHand - b.quantityOnHand
        : sortKey === 'threshold' ? a.minimumThreshold - b.minimumThreshold
        : statusOrder[a.stockStatus] - statusOrder[b.stockStatus]
      comparison = (sortDirection === 'ascending' ? comparison : -comparison)
      return comparison || a.itemDisplayName.localeCompare(b.itemDisplayName, 'en-PH')
    })
  }, [rows, search, sortDirection, sortKey, status])

  function sortBy(key: SortKey) {
    if (sortKey === key) setSortDirection((current) => current === 'ascending' ? 'descending' : 'ascending')
    else { setSortKey(key); setSortDirection('ascending') }
  }

  const headers: Array<{ key: SortKey; label: string; right?: boolean }> = [
    { key: 'item', label: 'Item' }, { key: 'unit', label: 'Reporting Unit' },
    { key: 'quantity', label: 'Quantity on Hand', right: true }, { key: 'threshold', label: 'Minimum Threshold', right: true },
    { key: 'status', label: 'Stock Status' },
  ]

  return <>
    <div className="mt-4 flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
      <h3 className="font-semibold text-[#19285f]">Inventory Items</h3>
      <div className="flex flex-col gap-2 sm:flex-row">
        <label className="sr-only" htmlFor="inventory-search">Search inventory</label>
        <input id="inventory-search" type="search" value={search} onChange={(event) => setSearch(event.target.value)} placeholder="Search inventory..." className="min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4 text-sm text-slate-800 outline-none transition focus:border-teal-500 focus:ring-2 focus:ring-teal-100 sm:w-64" />
        <label className="sr-only" htmlFor="inventory-status-filter">Filter by stock status</label>
        <span className="relative block"><select id="inventory-status-filter" value={status} onChange={(event) => setStatus(event.target.value as 'all' | StockStatus)} className="min-h-11 w-full appearance-none rounded-lg border border-slate-300 bg-white py-2 pl-4 pr-10 text-sm text-slate-800 outline-none transition focus:border-teal-500 focus:ring-2 focus:ring-teal-100"><option value="all">All statuses</option><option value="in_stock">In Stock</option><option value="low_stock">Low Stock</option><option value="out_of_stock">Out of Stock</option></select><svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute right-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-500 stroke-[1.75]" strokeLinecap="round" strokeLinejoin="round"><path d="m5 7 5 5 5-5"/></svg></span>
      </div>
    </div>

    <div className="mt-3 overflow-x-auto rounded-xl border border-slate-200"><table className="min-w-[54rem] w-full text-left">
      <thead className="border-b border-slate-200 bg-slate-100/80 text-[#19285f]"><tr>{headers.map((header) => <th key={header.key} aria-sort={sortKey === header.key ? sortDirection : 'none'} className={`px-4 py-3 text-sm font-semibold ${header.right ? 'text-right' : ''}`}><button type="button" onClick={() => sortBy(header.key)} className={`inline-flex w-full cursor-pointer items-center gap-1 rounded-sm outline-none hover:text-teal-700 focus-visible:ring-2 focus-visible:ring-teal-700 ${header.right ? 'justify-end' : ''}`}>{header.label}{sortKey === header.key ? <span aria-hidden="true">{sortDirection === 'ascending' ? '↑' : '↓'}</span> : null}</button></th>)}</tr></thead>
      <tbody className="divide-y divide-slate-200 bg-white">{visibleRows.length ? visibleRows.map((item) => <tr key={item.itemCode}><td className="px-4 py-3 font-semibold text-[#19285f]">{item.itemDisplayName}</td><td className="px-4 py-3 text-slate-600">{unitLabel(item)}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.quantityOnHand)} {displayUnit(item.baseUnit)}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.minimumThreshold)} {displayUnit(item.baseUnit)}</td><td className="px-4 py-3"><span className={`inline-flex rounded-full px-2.5 py-1 text-xs font-bold ${item.stockStatus === 'in_stock' ? 'bg-emerald-100 text-emerald-800' : item.stockStatus === 'low_stock' ? 'bg-amber-100 text-amber-800' : 'bg-red-100 text-red-800'}`}>{stockLabel(item.stockStatus)}</span></td></tr>) : <tr><td colSpan={5} className="px-4 py-8 text-center text-sm text-slate-500">No inventory items match the current filters.</td></tr>}</tbody>
    </table></div>
  </>
}
