'use client'

import { useState, type FormEvent } from 'react'
import type { InventoryBalance } from '../../lib/super-admin/inventory-administration'

type ProcurementItem = Pick<InventoryBalance,
  'inventory_item_id' | 'display_name' | 'base_unit' | 'reporting_unit'>

const wholeQuantity = /^[1-9]\d{0,9}$/
const unitLabel = (unit: string) => {
  const labels: Record<string, string> = {
    ream: 'reams', sheet: 'sheets', bottle: 'bottles', pack: 'packages',
    cartridge: 'cartridges', piece: 'pieces', square_foot: 'sq ft',
    meter: 'meters', milliliter: 'mL', linear_foot: 'linear ft',
  }
  return labels[unit] ?? unit.replaceAll('_', ' ')
}

export function SupplierProcurement({ branchName, items, onClose }: {
  branchName: string; items: ProcurementItem[]; onClose: () => void
}) {
  const [quantities, setQuantities] = useState<Record<string, string>>({})
  const requested = items.filter(item => (quantities[item.inventory_item_id] ?? '').trim() !== '')
  const valid = requested.length > 0 && requested.every(item =>
    wholeQuantity.test((quantities[item.inventory_item_id] ?? '').trim()))
  const openGmail = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (!valid) return
    const lines = requested.map((item, index) => {
      const quantity = quantities[item.inventory_item_id].trim()
      return `${index + 1}. ${item.display_name} - ${quantity} ${unitLabel(item.reporting_unit ?? item.base_unit)}`
    }).join('\n')
    const body = `Good day,\n\nWe would like to procure the following inventory items for ${branchName}:\n\n${lines}\n\nPlease confirm availability and pricing.\n\nThank you.`
    const url = `https://mail.google.com/mail/?view=cm&fs=1&su=${encodeURIComponent('STOCKS REPLENISHMENT')}&body=${encodeURIComponent(body)}`
    window.open(url, '_blank', 'noopener,noreferrer')
  }

  return <form onSubmit={openGmail} aria-label="Contact Supplier" className="space-y-3 rounded-xl border border-slate-200 bg-white p-4 shadow-sm sm:p-5">
    <div className="flex items-center justify-between gap-3">
      <h3 className="text-lg font-bold text-[#19285f]">Contact Supplier</h3>
      <button type="button" onClick={onClose} aria-label="Close procurement form"
        className="flex size-9 items-center justify-center rounded-lg text-slate-500 hover:bg-slate-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">×</button>
    </div>
    <p className="text-xs text-slate-500">{branchName}</p>
    {items.length === 0 ? <p className="text-sm text-slate-600">No items currently require replenishment.</p> :
      <div className="space-y-3">
        {items.map(item => {
          const quantity = quantities[item.inventory_item_id] ?? ''
          const invalid = quantity.trim() !== '' && !wholeQuantity.test(quantity.trim())
          return <div key={item.inventory_item_id} className="flex items-center gap-3">
            <div className="min-w-0 flex-1">
              <p className="break-words text-sm font-semibold text-slate-800">{item.display_name}</p>
              <p className="text-xs text-slate-500">{unitLabel(item.reporting_unit ?? item.base_unit)}</p>
            </div>
            <div className="w-28 shrink-0">
              <label className="sr-only" htmlFor={`procurement-${item.inventory_item_id}`}>Quantity to purchase for {item.display_name}</label>
              <input id={`procurement-${item.inventory_item_id}`} type="number" min="1" max="9999999999" step="1"
                placeholder="Qty" value={quantity} onChange={event => setQuantities(previous => ({
                  ...previous, [item.inventory_item_id]: event.target.value,
                }))}
                aria-invalid={invalid}
                className={`min-h-11 w-full rounded-lg border bg-white px-3 py-2 text-slate-900 focus-visible:outline-none focus-visible:ring-2 ${invalid ? 'border-red-500 focus-visible:ring-red-300' : 'border-slate-300 focus-visible:ring-teal-700'}`} />
              {invalid && <p role="alert" className="mt-1 text-xs text-red-700">Enter a positive whole quantity.</p>}
            </div>
          </div>
        })}
      </div>}
    <button type="submit" disabled={!valid} className="min-h-11 w-full rounded-lg bg-teal-700 px-4 py-2 font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 disabled:cursor-not-allowed disabled:bg-slate-400">
      Open in Gmail
    </button>
  </form>
}
