'use client'

import { useActionState, useEffect, useRef, useState } from 'react'
import { branchTransferAction, readStockRequestAvailability, type SourceStockAvailability } from '../app/staff/inventory/transfers/actions'
import type { TransferActionState } from '../lib/inventory/transfer-actions'
import type { Catalog } from './inventory-transfer-workspace'

type Line = { id: number; itemId: string; quantity: string }
const positiveWhole = /^[1-9]\d{0,9}$/
const control = 'mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-slate-900 focus:border-teal-700 focus:outline-none focus:ring-2 focus:ring-teal-200'
const label = (value: string) => {
  const names: Record<string, string> = {
    ream: 'Reams', sheet: 'Sheets', piece: 'Pieces', bottle: 'Bottles',
    pack: 'Packages', cartridge: 'Cartridges', square_foot: 'Square Feet',
    meter: 'Meters', linear_foot: 'Linear Feet', milliliter: 'Milliliters',
  }
  return names[value] ?? value.replaceAll('_', ' ').replace(/\b\w/g, x => x.toUpperCase())
}
const number = (value: number) => new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 }).format(value)

export function MultiItemStockRequestForm({ operationKey, catalog, branchId }: {
  operationKey: string; catalog: Catalog; branchId: string
}) {
  const [state, action, pending] = useActionState(branchTransferAction, {
    status: 'idle', message: '', key: operationKey,
  } as TransferActionState)
  const [sourceId, setSourceId] = useState(catalog.branches.find(branch => branch.id !== branchId)?.id ?? '')
  const [remarks, setRemarks] = useState('')
  const [lines, setLines] = useState<Line[]>(catalog.items.slice(0, 2).map((item, index) => ({
    id: index + 1, itemId: item.id, quantity: '',
  })))
  const [availability, setAvailability] = useState<SourceStockAvailability | null>(null)
  const [stockMessage, setStockMessage] = useState('Checking source stock…')
  const readVersion = useRef(0)

  const refreshAvailability = (source: string) => {
    const version = ++readVersion.current
    setAvailability(null)
    if (!source) { setStockMessage('Select an active source branch.'); return }
    setStockMessage('Checking source stock…')
    void readStockRequestAvailability(source).then(result => {
      if (version !== readVersion.current) return
      setAvailability(result)
      setStockMessage('')
    }).catch(() => {
      if (version !== readVersion.current) return
      setAvailability(null)
      setStockMessage('Source stock could not be confirmed. Refresh or choose the source branch again.')
    })
  }
  useEffect(() => {
    const version = ++readVersion.current
    if (sourceId) {
      void readStockRequestAvailability(sourceId).then(result => {
        if (version !== readVersion.current) return
        setAvailability(result)
        setStockMessage('')
      }).catch(() => {
        if (version !== readVersion.current) return
        setAvailability(null)
        setStockMessage('Source stock could not be confirmed. Refresh or choose the source branch again.')
      })
    }
    return () => { readVersion.current += 1 }
  }, [sourceId])

  const chosen = new Set(lines.map(line => line.itemId))
  const validate = (line: Line): string | null => {
    const item = catalog.items.find(candidate => candidate.id === line.itemId)
    const stock = availability?.source_branch_id === sourceId
      ? availability.items.find(candidate => candidate.item_id === line.itemId) : undefined
    if (!item || !stock) return 'Source stock is currently unavailable for this item.'
    if (stock.source_status === 'low_stock') return 'Cannot request this item. The source branch is currently LOW STOCK.'
    if (stock.source_status === 'out_of_stock') return 'Cannot request this item. The source branch is OUT OF STOCK.'
    if (stock.max_request_quantity < stock.min_request_quantity) return 'This item has no safely transferable stock available.'
    const value = line.quantity.trim()
    if (!positiveWhole.test(value)) return value ? 'Enter a positive whole quantity.' : 'Enter a requested quantity.'
    const quantity = Number(value)
    if (quantity < stock.min_request_quantity)
      return `Minimum request is ${stock.min_request_quantity} ${label(item.reporting_unit ?? item.base_unit)}.`
    if (quantity > stock.max_request_quantity)
      return `Requested quantity exceeds available transferable stock. Maximum allowed: ${stock.max_request_quantity} ${label(item.reporting_unit ?? item.base_unit)}.`
    return null
  }
  const invalidCount = availability ? lines.filter(line => validate(line) !== null).length : lines.length
  const allValid = !!sourceId && availability?.source_branch_id === sourceId && !stockMessage &&
    lines.length > 0 && invalidCount === 0 && !!remarks.trim() && remarks.trim().length <= 200 &&
    chosen.size === lines.length
  const payload = lines.map(line => {
    const item = catalog.items.find(candidate => candidate.id === line.itemId)
    return {
      item_id: line.itemId, unit: item?.reporting_unit ?? item?.base_unit ?? '',
      quantity: line.quantity.trim(),
    }
  })

  return <form action={action} aria-busy={pending} className="space-y-3 rounded-xl border border-slate-200 bg-white p-4">
    <h3 className="text-lg font-bold text-[#19285f]">Request Stock</h3>
    <input type="hidden" name="operation" value="request_batch"/>
    <input type="hidden" name="operation_id" value={state.key}/>
    <input type="hidden" name="items" value={JSON.stringify(payload)}/>
    <label className="block text-sm font-semibold">Source branch
      <select required className={`order-select ${control}`} name="source_branch_id" value={sourceId}
        onFocus={() => refreshAvailability(sourceId)}
        onChange={event => {
          const nextSource = event.target.value
          setSourceId(nextSource)
          setAvailability(null)
          setStockMessage(nextSource ? 'Checking source stock…' : 'Select an active source branch.')
        }}>
        <option value="" disabled>Select source branch</option>
        {catalog.branches.filter(branch => branch.id !== branchId).map(branch =>
          <option key={branch.id} value={branch.id}>{branch.name}</option>)}
      </select>
    </label>
    {stockMessage && <p role="status" className="text-xs text-amber-800">{stockMessage}</p>}
    <div className="flex items-center justify-between gap-3">
      <h4 className="font-bold text-[#19285f]">Inventory items</h4>
      <span className="text-xs text-slate-500">{lines.length} selected</span>
    </div>
    {lines.map((line, index) => {
      const item = catalog.items.find(candidate => candidate.id === line.itemId)
      const stock = availability?.source_branch_id === sourceId
        ? availability.items.find(candidate => candidate.item_id === line.itemId) : undefined
      const selectedUnit = item?.reporting_unit ?? item?.base_unit ?? ''
      const error = availability ? validate(line) : null
      return <div key={line.id} className="space-y-2 rounded-lg border border-slate-200 bg-white p-3">
        <div className="flex items-center justify-between gap-2">
          <span className="text-sm font-semibold text-slate-800">Item #{index + 1}</span>
          <button type="button" onClick={() => setLines(previous => previous.filter(candidate => candidate.id !== line.id))}
            className="min-h-9 rounded-lg px-2 text-xs font-semibold text-slate-600 hover:bg-slate-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">Remove</button>
        </div>
        <label className="block text-sm font-semibold">Inventory item
          <select className={`order-select ${control}`} required value={line.itemId}
            onChange={event => setLines(previous => previous.map(candidate => candidate.id === line.id ?
              { ...candidate, itemId: event.target.value, quantity: '' } : candidate))}>
            {catalog.items.filter(candidate => candidate.id === line.itemId || !chosen.has(candidate.id))
              .map(candidate => <option key={candidate.id} value={candidate.id}>{candidate.name}</option>)}
          </select>
        </label>
        <dl className="space-y-1 text-xs text-slate-600">
          <div className="flex items-center justify-between gap-3"><dt>Source stock</dt><dd>{stock ? `${number(stock.source_stock)} ${label(selectedUnit)}` : 'Unavailable'}</dd></div>
          <div className="flex items-center justify-between gap-3 font-semibold text-slate-800"><dt>Maximum request</dt><dd>{stock ? `${stock.max_request_quantity} ${label(selectedUnit)}` : 'Unavailable'}</dd></div>
        </dl>
        <div className="grid grid-cols-2 gap-3">
          <div className="block text-sm font-semibold">Requested quantity
            <input className={`${control} ${error ? 'border-red-500' : ''}`} type="number"
              min={stock?.min_request_quantity ?? 1} step="1"
              max={stock?.max_request_quantity ?? 9999999999}
              placeholder="Enter quantity" value={line.quantity} aria-invalid={!!error}
              onChange={event => setLines(previous => previous.map(candidate => candidate.id === line.id ?
                { ...candidate, quantity: event.target.value } : candidate))}/>
            {error && <p role="alert" className="mt-1 text-xs font-semibold text-red-700">{error}</p>}
          </div>
          <div>
            <p className="text-sm font-semibold">Request unit</p>
            <p className="mt-1 flex min-h-11 items-center rounded-lg bg-slate-50 px-3 text-sm text-slate-800">{label(selectedUnit)}</p>
          </div>
        </div>
        <p className="text-xs text-slate-600">ⓘ Minimum request: {stock?.min_request_quantity ?? 'Unavailable'} {label(selectedUnit)}</p>
      </div>
    })}
    <button type="button" disabled={lines.length >= catalog.items.length}
      onClick={() => {
        const next = catalog.items.find(item => !chosen.has(item.id))
        if (!next) return
        setLines(previous => [...previous, {
          id: Math.max(0, ...previous.map(item => item.id)) + 1,
          itemId: next.id, quantity: '',
        }])
      }}
      className="min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4 py-2 font-semibold text-teal-800 hover:bg-teal-50 disabled:opacity-50">
      + Add Another Item
    </button>
    <label className="block text-sm font-semibold">Reason / Remarks (required)
      <textarea name="reason" value={remarks} onChange={event => setRemarks(event.target.value)}
        maxLength={200} rows={3} required placeholder="Enter reason for requesting stocks..." className={control}/>
    </label>
    {availability && invalidCount > 0 && <p role="alert" className="text-xs font-semibold text-red-700">
      Cannot submit stock request. {invalidCount} {invalidCount === 1 ? 'item has' : 'items have'} an invalid or missing quantity. Correct or remove the affected {invalidCount === 1 ? 'item' : 'items'} to continue.
    </p>}
    <button type="submit" disabled={!allValid || pending}
      className="min-h-11 w-full rounded-lg bg-teal-700 px-4 py-2 font-semibold text-white hover:bg-teal-800 disabled:cursor-not-allowed disabled:bg-slate-400">
      {pending ? 'Recording…' : 'Request Stock'}
    </button>
    {state.status !== 'idle' && <p role={state.status === 'error' ? 'alert' : 'status'}
      className={state.status === 'error' ? 'text-sm font-semibold text-red-800' : 'text-sm font-semibold text-teal-800'}>
      {state.message}
    </p>}
  </form>
}
