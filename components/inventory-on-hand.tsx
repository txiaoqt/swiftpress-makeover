'use client'

import { createContext, useContext, useId, useState, type ReactNode } from 'react'
import { inventoryStockPresentation, type InventoryStockItem } from '../lib/inventory/stock-presentation'

const DisclosureContext = createContext<{ open: boolean; toggle: () => void; id: string } | null>(null)

// The parent places the summary and details in separate cells/rows or card sections.
export function InventoryOnHandProvider({ children }: { children: ReactNode }) {
  const [open, setOpen] = useState(false)
  const id = useId()
  return <DisclosureContext.Provider value={{ open, toggle: () => setOpen(value => !value), id }}>{children}</DisclosureContext.Provider>
}

export function InventoryOnHand({ item }: { item: InventoryStockItem }) {
  const stock = inventoryStockPresentation(item)
  const disclosure = useContext(DisclosureContext)
  return <div className="min-w-0 max-w-full break-words text-slate-900">
    <span className="block text-3xl font-extrabold tabular-nums leading-tight">{stock.value}</span>
    <span className="mt-0.5 block text-xs font-medium text-slate-600">{stock.label}</span>
    {stock.unverified ? <span className="mt-1 block text-xs font-semibold text-amber-800">Unverified</span> : null}
    {stock.secondary.map(line => <span key={line} className="mt-1 block text-sm font-medium leading-5">{line}</span>)}
    {stock.details.length && disclosure ? <button type="button" aria-expanded={disclosure.open} aria-controls={disclosure.id} onClick={disclosure.toggle} className="mt-2 min-h-10 cursor-pointer rounded py-1 text-xs font-semibold text-teal-800 underline underline-offset-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">{disclosure.open ? 'Hide details' : 'View details'}</button> : null}
  </div>
}

export function InventoryOnHandDetails({ item, tableColumns }: { item: InventoryStockItem; tableColumns?: number }) {
  const stock = inventoryStockPresentation(item)
  const disclosure = useContext(DisclosureContext)
  if (!disclosure || !stock.details.length) return null
  const content = <dl className="grid min-w-0 gap-4 text-sm sm:grid-cols-2">{stock.details.map(({ label, value }) => <div key={label}><dt className="font-semibold text-slate-900">{label}</dt><dd className="whitespace-pre-line break-words text-slate-600">{value}</dd></div>)}</dl>
  return tableColumns ? <tr id={disclosure.id} hidden={!disclosure.open}><td colSpan={tableColumns} className="bg-slate-50 px-5 py-4">{content}</td></tr> : <div id={disclosure.id} hidden={!disclosure.open} className="mt-3 border-t border-slate-200 pt-3">{content}</div>
}
