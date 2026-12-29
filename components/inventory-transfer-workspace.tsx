'use client'

import Link from '@/web/link'
import { useActionState, useState } from 'react'

import { branchTransferAction } from '../app/staff/inventory/transfers/actions'
import { superTransferAction } from '../app/super-admin/inventory/transfers/actions'
import type { TransferActionState } from '../lib/inventory/transfer-actions'
import { MultiItemStockRequestForm } from './multi-item-stock-request-form'
import { PhysicalPackageDispatch, PhysicalPackageReceipt } from './physical-package-transfer'
import { PhysicalPackageReturn } from './physical-package-return'

export type Transfer = {
  id: string; batch_id: string | null; source_branch_id: string; source_branch_name: string
  destination_branch_id: string; destination_branch_name: string
  inventory_item_id: string; item_name: string; selected_unit: string; selected_quantity: number
  base_unit: string; conversion: number; requested_base: number; approved_base: number
  dispatched_base: number; received_base: number; returned_base: number; written_off_base: number
  in_transit_base: number; status: string; created_at: string
  events: { operation_id: string; event_type: string; quantity_base: number; reason: string | null
    evidence_reference: string | null; created_at: string }[]
}
export type Catalog = {
  branches: { id: string; name: string }[]
  items: { id: string; name: string; base_unit: string; reporting_unit: string | null; conversion: number; min_request_quantity?: number }[]
}
type Role = 'branch' | 'super'
type Props = { role: Role; branchId?: string; transfers: Transfer[]; catalog: Catalog
  requestKey?: string; operationKeys: Record<string, string> }

const control = 'mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-slate-900 focus:border-teal-700 focus:outline-none focus:ring-2 focus:ring-teal-200'
const button = 'min-h-11 rounded-lg bg-teal-700 px-4 py-2 font-semibold text-white hover:bg-teal-800 disabled:bg-slate-400'

function Form({ role, operation, transfer, operationKey, catalog, branchId }: {
  role: Role; operation: string; transfer?: Transfer; operationKey: string; catalog: Catalog; branchId?: string
}) {
  const [state, action, pending] = useActionState(role === 'branch' ? branchTransferAction : superTransferAction,
    { status: 'idle', message: '', key: operationKey } as TransferActionState)
  const [selectedItemId, setSelectedItemId] = useState(catalog.items[0]?.id ?? '')
  const selectedItem = catalog.items.find(item => item.id === selectedItemId)
  const label = operation === 'request' ? 'Request stock' : operation === 'decide' ? 'Stock-only approval or rejection' : 'Cancel request'
  return <form action={action} className="space-y-3 rounded-xl border border-slate-200 bg-white p-4" aria-busy={pending}>
    <h3 className="font-bold text-[#19285f]">{label}</h3>
    <input type="hidden" name="operation" value={operation} />
    <input type="hidden" name="operation_id" value={state.key} />
    {transfer && <input type="hidden" name="transfer_id" value={transfer.id} />}
    {operation === 'request' && <>
      <label className="block text-sm font-semibold">Source branch
        <select className={`order-select ${control}`} name="source_branch_id" required defaultValue="">
          <option value="" disabled>Select source branch</option>
          {catalog.branches.filter(branch => branch.id !== branchId).map(branch =>
            <option key={branch.id} value={branch.id}>{branch.name}</option>)}
        </select>
      </label>
      <label className="block text-sm font-semibold">Inventory item
        <select className={`order-select ${control}`} name="inventory_item_id" value={selectedItemId}
          onChange={event => setSelectedItemId(event.target.value)} required>
          {catalog.items.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}
        </select>
      </label>
      <input type="hidden" name="unit" value={selectedItem?.reporting_unit ?? selectedItem?.base_unit ?? ''} />
      {selectedItem && <p className="text-sm text-slate-600">
        Request unit: {selectedItem.reporting_unit ?? selectedItem.base_unit}.
        {selectedItem.reporting_unit && <> 1 {selectedItem.reporting_unit} = {selectedItem.conversion} {selectedItem.base_unit}.</>}
      </p>}
    </>}
    {operation === 'decide' && <label className="block text-sm font-semibold">Decision
      <select name="decision" className={`order-select ${control}`} required defaultValue="approve">
        <option value="approve">Approve full requested quantity</option><option value="reject">Reject</option>
      </select>
    </label>}
    {operation === 'request' && <label className="block text-sm font-semibold">
      Whole quantity in selected unit
      <input className={control} type="number" name="quantity" min="1" step="1"
        max="9999999999" required />
    </label>}
    {operation === 'decide' && transfer && <>
      <input type="hidden" name="quantity" value={transfer.selected_quantity} />
      <p className="text-sm text-slate-700">Requested quantity: {transfer.selected_quantity} {transfer.selected_unit}</p>
      <p className="text-sm text-amber-900">Legacy stock-only approval updates quantities but does not establish physical package evidence. Packages remain Unverified. For a Verified source item, use the separate physical-package approval above instead.</p>
    </>}
    {['request', 'cancel', 'decide'].includes(operation) && <label className="block text-sm font-semibold">
      {operation === 'request' ? 'Reason / Remarks (required)' : 'Reason (optional)'}
      <textarea className={control} name="reason" maxLength={200} rows={2} required={operation === 'request'} />
    </label>}
    <button className={button} type="submit" disabled={pending}>{pending ? 'Recording…' : label}</button>
    {state.status !== 'idle' && <p role={state.status === 'error' ? 'alert' : 'status'}
      className={state.status === 'error' ? 'text-sm font-semibold text-red-800' : 'text-sm font-semibold text-teal-800'}>
      {state.message}</p>}
  </form>
}

export function InventoryTransferWorkspace({ role, branchId, transfers, catalog, requestKey, operationKeys }: Props) {
  const groups = new Map<string, { id: string; batch: boolean; items: Transfer[] }>()
  for (const transfer of transfers) {
    const id = transfer.batch_id ?? transfer.id
    const group = groups.get(id) ?? { id, batch: transfer.batch_id !== null, items: [] }
    group.items.push(transfer)
    groups.set(id, group)
  }
  return <main className="min-h-screen bg-slate-50 px-4 py-8 text-slate-900 sm:px-6">
    <div className="mx-auto max-w-6xl space-y-6">
      <header><Link href={role === 'branch' ? '/staff/inventory' : '/super-admin/inventory'} className="mb-4 inline-flex min-h-11 items-center rounded-lg border border-slate-300 bg-white px-4 py-2 font-semibold text-slate-700 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">Back to Inventory</Link>
        <h1 className="text-3xl font-extrabold text-[#19285f]">Interbranch Stock Requests</h1>
        <p className="mt-2 text-slate-600">Track requests, atomic stock decisions, and immutable movement history.</p></header>
      {role === 'branch' && requestKey && <section aria-label="Request stock" className="max-w-2xl">
        <MultiItemStockRequestForm operationKey={requestKey} catalog={catalog} branchId={branchId ?? ''} />
      </section>}
      <section aria-label="Transfer history" className="space-y-4">
        <h2 className="text-xl font-bold text-[#19285f]">Requests and transfers</h2>
        {transfers.length === 0 && <p className="rounded-xl bg-white p-5 text-slate-600">No transfer requests are available.</p>}
        {[...groups.values()].map(group => <section key={group.id} className="space-y-3">
          {group.batch && <h3 className="rounded-lg bg-teal-50 p-3 font-bold text-[#123f5b]">
            Stock request · {group.items.length} inventory {group.items.length === 1 ? 'item' : 'items'}
          </h3>}
          {group.items.map(transfer => {
          const operations = role === 'super' ? []
            : transfer.status === 'requested' && transfer.source_branch_id === branchId ? ['decide']
              : transfer.status === 'requested' && transfer.destination_branch_id === branchId ? ['cancel'] : []
          return <article key={transfer.id} className="rounded-xl border border-slate-200 bg-white p-5">
            <div className="flex flex-wrap items-center justify-between gap-2"><h3 className="min-w-0 text-lg font-bold text-[#19285f] [overflow-wrap:anywhere]">
              {transfer.item_name}</h3><span className="rounded-full bg-teal-50 px-3 py-1 text-sm font-bold capitalize text-teal-800">
                {transfer.status.replaceAll('_', ' ')}</span></div>
            <p className="mt-2 text-sm text-slate-700">{transfer.source_branch_name} → {transfer.destination_branch_name}</p>
            <p className="mt-2 text-sm text-slate-700">Requested: {transfer.selected_quantity} {transfer.selected_unit}
              {' · '}Transferred: {transfer.received_base} {transfer.base_unit}</p>
            {operations.length > 0 && <div className="mt-4 grid gap-3 lg:grid-cols-2">{operations.map(operation =>
              <div key={operation} className="space-y-3">
                {operation === 'decide' && <PhysicalPackageDispatch transferId={transfer.id}
                  requestedBase={transfer.requested_base} quantity={transfer.selected_quantity}
                  unit={transfer.selected_unit} operationKey={operationKeys[`${transfer.id}:decide`]} />}
                <Form role={role} operation={operation} transfer={transfer}
                  operationKey={operationKeys[`${transfer.id}:${operation}`]} catalog={catalog} />
              </div>)}</div>}
            {role === 'super' && transfer.status === 'dispatched' && transfer.in_transit_base > 0 &&
              <PhysicalPackageReturn transferId={transfer.id}
                operationKey={operationKeys[`${transfer.id}:return`]}/>} 
            {role === 'branch' && transfer.status === 'settled' &&
              transfer.destination_branch_id === branchId &&
              <PhysicalPackageReceipt transferId={transfer.id}
                operationKey={operationKeys[`${transfer.id}:receipt`]}
                discrepancyOperationKey={operationKeys[`${transfer.id}:discrepancy`]} />}
            <details className="mt-4"><summary className="order-disclosure cursor-pointer font-semibold text-teal-800">Audit history</summary>
              <ol className="mt-2 space-y-2 text-sm text-slate-700">{transfer.events.map(event =>
                <li key={event.operation_id}>{new Date(event.created_at).toLocaleString('en-PH')} · {event.event_type.replaceAll('_', ' ')}
                  {event.quantity_base > 0 && ` · ${event.quantity_base} ${transfer.base_unit}`}
                  {event.reason && ` · ${event.reason}`}{event.evidence_reference && ` · Reference: ${event.evidence_reference}`}</li>)}</ol>
            </details>
          </article>
          })}
        </section>)}
      </section>
    </div>
  </main>
}
