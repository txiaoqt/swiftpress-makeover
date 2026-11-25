'use client'

import { useState, type FormEvent } from 'react'
import type { InventoryBalance, InventoryBranch } from '../../lib/super-admin/inventory-administration'

type ProcurementItem = Pick<InventoryBalance,
  'branch_id' | 'inventory_item_id' | 'display_name' | 'base_unit' | 'reporting_unit'>

type Row = { id: number; itemId: string; quantity: string }
const wholeQuantity = /^[1-9]\d{0,9}$/
const unitLabel = (unit: string) => {
  const labels: Record<string, string> = {
    ream: 'reams', sheet: 'sheets', bottle: 'bottles', pack: 'packages',
    cartridge: 'cartridges', piece: 'pieces', square_foot: 'sq ft',
    meter: 'meters', milliliter: 'mL', linear_foot: 'linear ft',
  }
  return labels[unit] ?? unit.replaceAll('_', ' ')
}
const field = 'min-h-10 w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'

export function SupplierProcurement({ selectedBranchId, branches, items, onClose }: {
  selectedBranchId: string | null
  branches: InventoryBranch[]
  items: ProcurementItem[]
  onClose: () => void
}) {
  const [branchId, setBranchId] = useState(selectedBranchId ?? '')
  const [rows, setRows] = useState<Row[]>([{ id: 1, itemId: '', quantity: '' }])
  const [nextId, setNextId] = useState(2)
  const available = items.filter(item => item.branch_id === branchId)
  const selectedIds = new Set(rows.map(row => row.itemId).filter(Boolean))
  const selectedBranch = branches.find(branch => branch.id === branchId)
  const valid = !!selectedBranch && rows.length > 0 &&
    rows.every(row => !!row.itemId && available.some(item => item.inventory_item_id === row.itemId) &&
      wholeQuantity.test(row.quantity.trim())) && selectedIds.size === rows.length
  const openGmail = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (!valid || !selectedBranch) return
    const lines = rows.map((row, index) => {
      const item = available.find(candidate => candidate.inventory_item_id === row.itemId)!
      return `${index + 1}. ${item.display_name} - ${row.quantity.trim()} ${unitLabel(item.reporting_unit ?? item.base_unit)}`
    }).join('\n')
    const body = `Good day,\n\nWe would like to procure the following inventory items for ${selectedBranch.name}:\n\n${lines}\n\nPlease confirm availability and pricing.\n\nThank you.`
    const url = `https://mail.google.com/mail/?view=cm&fs=1&su=${encodeURIComponent('STOCKS REPLENISHMENT')}&body=${encodeURIComponent(body)}`
    window.open(url, '_blank', 'noopener,noreferrer')
  }

  return <form onSubmit={openGmail} aria-label="Contact Supplier" className="space-y-4 rounded-md border border-slate-200 bg-white p-4 shadow-sm sm:p-5">
    <div className="flex items-center justify-between gap-3">
      <h3 className="text-lg font-bold text-[#19285f]">Contact Supplier</h3>
      <button type="button" onClick={onClose} aria-label="Close supplier form" className="flex size-9 items-center justify-center rounded-md text-slate-600 hover:bg-slate-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">×</button>
    </div>
    <label className="block text-sm font-semibold text-slate-700">Branch
      <select className={`${field} mt-1 order-select`} value={branchId} required
        onChange={event => { setBranchId(event.target.value); setRows([{ id: 1, itemId: '', quantity: '' }]); setNextId(2) }}>
        <option value="" disabled>{branches.length === 0 ? 'No active branches' : 'Select branch'}</option>
        {branches.map(branch => <option key={branch.id} value={branch.id}>{branch.name}</option>)}
      </select>
    </label>
    <div className="flex items-center justify-between gap-3">
      <h4 className="text-sm font-bold text-slate-800">Items to Purchase</h4>
      <span className="text-xs text-slate-500">{rows.length} {rows.length === 1 ? 'item' : 'items'}</span>
    </div>
    <div className="grid grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)_2rem] gap-2 text-xs font-semibold text-slate-600">
      <span>Inventory Item</span><span>Quantity</span><span className="sr-only">Remove</span>
    </div>
    <div className="space-y-2">
      {rows.map(row => {
        const item = available.find(candidate => candidate.inventory_item_id === row.itemId)
        const invalid = row.quantity.trim() !== '' && !wholeQuantity.test(row.quantity.trim())
        return <div key={row.id} className="grid grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)_2rem] items-center gap-2">
          <label className="min-w-0"><span className="sr-only">Inventory Item</span>
            <select aria-label="Inventory Item" className={`order-select ${field}`} required value={row.itemId}
              onChange={event => setRows(previous => previous.map(candidate => candidate.id === row.id ? { ...candidate, itemId: event.target.value } : candidate))}>
              <option value="">Select item</option>
              {available.filter(candidate => candidate.inventory_item_id === row.itemId || !selectedIds.has(candidate.inventory_item_id))
                .map(candidate => <option key={candidate.inventory_item_id} value={candidate.inventory_item_id}>{candidate.display_name}</option>)}
            </select>
          </label>
          <label className="relative min-w-0"><span className="sr-only">Quantity</span>
            <input type="number" min="1" max="9999999999" step="1" inputMode="numeric"
              placeholder="Qty" required value={row.quantity} aria-invalid={invalid} aria-label="Quantity"
              onChange={event => setRows(previous => previous.map(candidate => candidate.id === row.id ? { ...candidate, quantity: event.target.value } : candidate))}
              className={`${field} pr-14 ${invalid ? 'border-red-500' : ''}`} />
            {item && <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-2 flex items-center text-[10px] text-slate-500">{unitLabel(item.reporting_unit ?? item.base_unit)}</span>}
          </label>
          <button type="button" aria-label="Remove item" disabled={rows.length === 1}
            onClick={() => setRows(previous => previous.filter(candidate => candidate.id !== row.id))}
            className="flex size-8 items-center justify-center rounded-md text-slate-600 hover:bg-slate-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 disabled:opacity-40">×</button>
          {invalid && <p role="alert" className="col-span-3 text-xs text-red-700">Enter a positive whole quantity.</p>}
        </div>
      })}
    </div>
    <button type="button" disabled={!branchId || rows.length >= available.length}
      onClick={() => { setRows(previous => [...previous, { id: nextId, itemId: '', quantity: '' }]); setNextId(previous => previous + 1) }}
      className="min-h-9 rounded-md border border-slate-300 bg-white px-3 text-sm font-semibold text-slate-700 hover:bg-slate-50 disabled:opacity-50">+ Add Item</button>
    <div className="border-t border-slate-200 pt-3">
      <button type="submit" disabled={!valid}
        className="min-h-11 w-full rounded-md bg-slate-950 px-4 py-2 text-sm font-semibold text-white hover:bg-slate-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 disabled:cursor-not-allowed disabled:bg-slate-300">Open in Gmail</button>
    </div>
  </form>
}

/** Keep the context-specific shortage shortcut separate from the general supplier form. */
export function QuickSupplierReplenishment({ branchName, items, onClose }: {
  branchName: string; items: ProcurementItem[]; onClose: () => void
}) {
  const [quantities, setQuantities] = useState<Record<string, string>>({})
  const requested = items.filter(item => (quantities[item.inventory_item_id] ?? '').trim() !== '')
  const valid = requested.length > 0 &&
    requested.every(item => wholeQuantity.test((quantities[item.inventory_item_id] ?? '').trim()))
  const openGmail = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (!valid) return
    const lines = requested.map((item, index) =>
      `${index + 1}. ${item.display_name} - ${quantities[item.inventory_item_id].trim()} ${unitLabel(item.reporting_unit ?? item.base_unit)}`
    ).join('\n')
    const body = `Good day,\n\nWe would like to procure the following inventory items for ${branchName}:\n\n${lines}\n\nPlease confirm availability and pricing.\n\nThank you.`
    const url = `https://mail.google.com/mail/?view=cm&fs=1&su=${encodeURIComponent('STOCKS REPLENISHMENT')}&body=${encodeURIComponent(body)}`
    window.open(url, '_blank', 'noopener,noreferrer')
  }
  return <form onSubmit={openGmail} aria-label="Quick supplier replenishment" className="max-w-2xl space-y-3 rounded-md border border-slate-200 bg-white p-4 shadow-sm sm:p-5">
    <div className="flex items-center justify-between gap-3">
      <h3 className="text-base font-bold text-[#19285f]">Quick Replenishment</h3>
      <button type="button" onClick={onClose} aria-label="Close quick replenishment" className="flex size-8 items-center justify-center rounded-md text-slate-600 hover:bg-slate-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">×</button>
    </div>
    <p className="text-xs text-slate-500">{branchName}</p>
    {items.length === 0 ? <p className="text-sm text-slate-600">No items match this stock status.</p> :
      <div className="space-y-3">{items.map(item => {
        const quantity = quantities[item.inventory_item_id] ?? ''
        const invalid = quantity.trim() !== '' && !wholeQuantity.test(quantity.trim())
        return <div key={item.inventory_item_id} className="flex items-center gap-3">
          <div className="min-w-0 flex-1">
            <p className="break-words text-sm font-semibold text-slate-800">{item.display_name}</p>
            <p className="text-xs text-slate-500">{unitLabel(item.reporting_unit ?? item.base_unit)}</p>
          </div>
          <div className="w-28 shrink-0">
            <label className="sr-only" htmlFor={`quick-procurement-${item.inventory_item_id}`}>Quantity to purchase for {item.display_name}</label>
            <input id={`quick-procurement-${item.inventory_item_id}`} type="number" min="1" max="9999999999" step="1" placeholder="Qty"
              value={quantity} aria-invalid={invalid}
              onChange={event => setQuantities(previous => ({ ...previous, [item.inventory_item_id]: event.target.value }))}
              className={`min-h-10 w-full rounded-md border bg-white px-3 py-2 text-sm text-slate-900 focus-visible:outline-none focus-visible:ring-2 ${invalid ? 'border-red-500 focus-visible:ring-red-300' : 'border-slate-300 focus-visible:ring-teal-700'}`} />
            {invalid && <p role="alert" className="mt-1 text-xs text-red-700">Enter a positive whole quantity.</p>}
          </div>
        </div>
      })}</div>}
    <button type="submit" disabled={!valid} className="min-h-10 w-full rounded-md bg-teal-700 px-4 py-2 text-sm font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 disabled:cursor-not-allowed disabled:bg-slate-300">Open in Gmail</button>
  </form>
}
