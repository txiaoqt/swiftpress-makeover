'use client'

import { useMemo, useState } from 'react'

import { InventoryRestockCard, type BranchInventoryItem } from './inventory-restock-card'

type StatusFilter = 'all' | 'low' | 'in_stock'

const categories = [
  ['all', 'All Items'], ['binding', 'Binding'], ['finishing', 'Finishing'],
  ['ink_toner', 'Ink & Toner'], ['paper', 'Paper'], ['photo_paper', 'Photo Paper'], ['tarpaulin', 'Tarpaulin'],
] as const

export function InventoryList({ items }: { items: BranchInventoryItem[] }) {
  const [search, setSearch] = useState('')
  const [category, setCategory] = useState<(typeof categories)[number][0]>('all')
  const [status, setStatus] = useState<StatusFilter>('all')
  const [balances, setBalances] = useState<Record<string, number>>(() => Object.fromEntries(items.map((item) => [item.inventoryItemId, item.quantityOnHand])))

  const filteredItems = useMemo(() => {
    const term = search.trim().toLocaleLowerCase('en-PH')
    return items.filter((item) => {
      const balance = balances[item.inventoryItemId] ?? item.quantityOnHand
      const lowStock = balance <= item.minimumThreshold
      const searchValues = [item.displayName, item.code, item.category, item.baseUnit, item.reportingUnit ?? '']
      return (category === 'all' || item.category === category)
        && (status === 'all' || status === 'low' && lowStock || status === 'in_stock' && !lowStock)
        && (!term || searchValues.some((value) => value.toLocaleLowerCase('en-PH').includes(term)))
    })
  }, [balances, category, items, search, status])

  const filtersActive = search.trim() !== '' || category !== 'all' || status !== 'all'
  const clearFilters = () => { setSearch(''); setCategory('all'); setStatus('all') }

  return <div className="rounded-xl border border-slate-200 bg-white p-4 sm:p-5">
    <div className="sticky top-[4.5rem] z-10 -mx-4 -mt-4 border-b border-slate-200 bg-white px-4 pb-3 pt-4 sm:-mx-5 sm:-mt-5 sm:px-5 sm:pt-5">
      <div className="flex flex-col gap-3 sm:flex-row">
        <label className="relative flex-1"><span className="sr-only">Search inventory items</span><svg aria-hidden="true" viewBox="0 0 24 24" className="absolute left-3.5 top-1/2 size-[18px] -translate-y-1/2 fill-none stroke-slate-400 stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="11" cy="11" r="7"/><path d="m16 16 4 4"/></svg><input type="search" value={search} onChange={(event) => setSearch(event.target.value)} placeholder="Search inventory items..." className="min-h-11 w-full rounded-lg border border-slate-300 bg-white pl-10 pr-4 text-sm outline-none transition focus:border-teal-500 focus:ring-2 focus:ring-teal-100" /></label>
        <label className="sm:w-48"><span className="sr-only">Filter by stock status</span><span className="relative block"><select value={status} onChange={(event) => setStatus(event.target.value as StatusFilter)} className="min-h-11 w-full appearance-none rounded-lg border border-slate-300 bg-white py-2 pl-4 pr-10 text-sm outline-none transition focus:border-teal-500 focus:ring-2 focus:ring-teal-100"><option value="all">All Statuses</option><option value="low">Low Stock</option><option value="in_stock">In Stock</option></select><svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute right-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-500 stroke-[1.75]" strokeLinecap="round" strokeLinejoin="round"><path d="m5 7 5 5 5-5"/></svg></span></label>
      </div>
      <div className="mt-3 overflow-x-auto"><div role="group" aria-label="Inventory categories" className="flex min-w-max">{categories.filter(([value]) => value === 'all' || items.some(item => item.category === value)).map(([value, label]) => <button key={value} type="button" aria-pressed={category === value} onClick={() => setCategory(value)} className={`relative min-h-10 whitespace-nowrap px-3 text-sm outline-none transition-colors after:absolute after:inset-x-3 after:bottom-0 after:h-0.5 after:bg-teal-600 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-teal-700 ${category === value ? 'font-semibold text-teal-700 after:opacity-100' : 'text-slate-600 after:opacity-0 hover:bg-teal-50/60 hover:text-teal-700'}`}>{label}</button>)}</div></div>
    </div>

    <div className="mt-4 space-y-3">{filteredItems.length ? filteredItems.map((item) => <InventoryRestockCard key={item.inventoryItemId} item={item} onBalanceChange={(balance) => setBalances((current) => ({ ...current, [item.inventoryItemId]: balance }))} />) : <div className="rounded-lg bg-slate-50 px-5 py-6 text-center"><p className="text-sm font-medium text-slate-600">No inventory items match your filters.</p>{filtersActive ? <button type="button" onClick={clearFilters} className="mt-3 text-sm font-semibold text-teal-700 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">Clear filters</button> : null}</div>}</div>
  </div>
}
