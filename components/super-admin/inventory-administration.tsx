'use client'

import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { useActionState, useState } from 'react'
import { useFormStatus } from 'react-dom'
import { StatusNotice } from '@/components/ui/status-notice'

import {
  adjustSuperAdminInventoryAction, restockSuperAdminInventoryAction,
  updateSuperAdminInventoryThresholdAction,
  type InventoryActionState, type ThresholdActionState,
} from '../../app/super-admin/inventory/actions'
import type { InventoryBalance, InventoryWorkspace, ReconciliationIssue } from '../../lib/super-admin/inventory-administration'

const control = 'min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const button = 'min-h-11 rounded-lg bg-teal-700 px-4 py-2 font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50'
const panel = 'rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6'
const issueLabel: Record<ReconciliationIssue, string> = {
  nonzero_balance_without_ledger: 'Nonzero balance without a ledger entry',
  nonzero_ledger_start: 'First ledger entry did not start at zero',
  ledger_chain_break: 'Ledger entries do not form a continuous chain',
  current_balance_mismatch: 'Latest ledger balance differs from current stock',
}
const number = (v: number) => new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 }).format(v)
const unit = (v: string) => v.replaceAll('_', ' ')
const date = (v: string) => new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(v))
const url = (branch: string | null, page = 1) => `/super-admin/inventory${branch ? `?branch=${encodeURIComponent(branch)}&page=${page}` : page > 1 ? `?page=${page}` : ''}`
function scaled(text: string): bigint | null {
  const match = /^(\d+)(?:\.(\d{1,4}))?$/.exec(text)
  return match ? BigInt(match[1]) * BigInt(10000) + BigInt((match[2] ?? '').padEnd(4, '0') || '0') : null
}
function basePreview(quantity: string, selectedUnit: string, item: InventoryBalance): string | null {
  const entered = scaled(quantity)
  if (entered === null) return null
  const conversion = selectedUnit === item.base_unit ? BigInt(10000) : scaled(String(item.units_per_reporting_unit))
  if (conversion === null) return null
  const product = entered * conversion
  if (product % BigInt(10000) !== BigInt(0)) return 'More than four base-unit decimal places'
  const result = product / BigInt(10000)
  const whole = result / BigInt(10000)
  const fraction = (result % BigInt(10000)).toString().padStart(4, '0').replace(/0+$/, '')
  return `${whole}${fraction ? `.${fraction}` : ''} ${unit(item.base_unit)}`
}

function Submit({ children }: { children: React.ReactNode }) {
  const { pending } = useFormStatus()
  return <button className={button} disabled={pending}>{pending ? 'Saving…' : children}</button>
}
function Feedback({ state }: { state: { status: string; message: string } }) {
  return state.message ? <StatusNotice tone={state.status === 'error' ? 'error' : 'success'}>{state.message}</StatusNotice> : null
}

function RestockForm({ item, requestKey }: { item: InventoryBalance; requestKey: string }) {
  const initial: InventoryActionState = { status: 'idle', message: '', idempotencyKey: requestKey }
  const [state, action] = useActionState(restockSuperAdminInventoryAction, initial)
  const [quantity, setQuantity] = useState('')
  const [selectedUnit, setSelectedUnit] = useState(item.base_unit)
  const preview = basePreview(quantity, selectedUnit, item)
  return <form action={action} className="space-y-4">
    <input type="hidden" name="branch_id" value={item.branch_id} /><input type="hidden" name="inventory_item_id" value={item.inventory_item_id} />
    <input type="hidden" name="idempotency_key" value={state.idempotencyKey} />
    <h3 className="text-lg font-bold text-[#17365d]">Restock {item.display_name}</h3>
    <div className="grid gap-3 sm:grid-cols-2"><label className="block text-sm font-semibold">Quantity
      <input className={`${control} mt-1`} name="quantity" inputMode="decimal" required value={quantity} onChange={e => setQuantity(e.target.value)} placeholder="0.0000" />
    </label><label className="block text-sm font-semibold">Stock unit
      <select className={`${control} mt-1`} name="stock_unit" value={selectedUnit} onChange={e => setSelectedUnit(e.target.value)}>
        <option value={item.base_unit}>{unit(item.base_unit)}</option>
        {item.reporting_unit && item.reporting_unit !== item.base_unit && <option value={item.reporting_unit}>{unit(item.reporting_unit)}</option>}
      </select></label></div>
    {item.reporting_unit && <p className="text-sm text-slate-600">1 {unit(item.reporting_unit)} = {number(item.units_per_reporting_unit)} {unit(item.base_unit)}.</p>}
    {preview && <p className="text-sm font-semibold text-teal-800">Base quantity to add: {preview}</p>}
    <label className="block text-sm font-semibold">Note (optional)<textarea className={`${control} mt-1`} name="reason" maxLength={200} rows={2} /></label>
    <Submit>Record restock</Submit><Feedback state={state} />
  </form>
}
function AdjustmentForm({ item, requestKey }: { item: InventoryBalance; requestKey: string }) {
  const initial: InventoryActionState = { status: 'idle', message: '', idempotencyKey: requestKey }
  const [state, action] = useActionState(adjustSuperAdminInventoryAction, initial)
  return <form action={action} className="space-y-4">
    <input type="hidden" name="branch_id" value={item.branch_id} /><input type="hidden" name="inventory_item_id" value={item.inventory_item_id} />
    <input type="hidden" name="idempotency_key" value={state.idempotencyKey} />
    <h3 className="text-lg font-bold text-[#17365d]">Correct {item.display_name}</h3>
    <p className="text-sm text-slate-600">Use a manual adjustment to correct a recorded balance. Use Restock for routine stock additions.</p>
    <div className="grid gap-3 sm:grid-cols-2"><label className="block text-sm font-semibold">Direction
      <select className={`${control} mt-1`} name="direction"><option value="increase">Increase</option><option value="decrease">Decrease</option></select>
    </label><label className="block text-sm font-semibold">Quantity ({unit(item.base_unit)})
      <input className={`${control} mt-1`} name="quantity" inputMode="decimal" required placeholder="0.0000" />
    </label></div>
    <label className="block text-sm font-semibold">Reason (required)<textarea className={`${control} mt-1`} name="reason" maxLength={200} required rows={2} /></label>
    <Submit>Record correction</Submit><Feedback state={state} />
  </form>
}
function ThresholdForm({ item }: { item: InventoryBalance }) {
  const initial: ThresholdActionState = { status: 'idle', message: '' }
  const [state, action] = useActionState(updateSuperAdminInventoryThresholdAction, initial)
  return <form action={action} className="space-y-4">
    <input type="hidden" name="branch_id" value={item.branch_id} /><input type="hidden" name="inventory_item_id" value={item.inventory_item_id} />
    <input type="hidden" name="expected_threshold" value={item.minimum_threshold} />
    <h3 className="text-lg font-bold text-[#17365d]">Minimum threshold for {item.display_name}</h3>
    <p className="text-sm text-slate-600">Current threshold: {number(item.minimum_threshold)} {unit(item.base_unit)}. Low stock means quantity on hand is less than or equal to this threshold.</p>
    <label className="block text-sm font-semibold">New threshold ({unit(item.base_unit)})
      <input className={`${control} mt-1`} name="target_threshold" inputMode="decimal" required defaultValue={item.minimum_threshold} />
    </label>
    <Submit>Update threshold</Submit><Feedback state={state} />
  </form>
}

export function InventoryAdministration({ workspace, requestKeys }: {
  workspace: InventoryWorkspace; requestKeys: Record<string, { restock: string; adjustment: string }>
}) {
  const router = useRouter()
  const { inventory, transactions, reconciliation } = workspace
  const selectedBranch = inventory.selected_branch_id
  const [selectedItemId, setSelectedItemId] = useState<string | null>(null)
  const [operation, setOperation] = useState<'restock' | 'adjustment' | 'threshold'>('restock')
  const selectedItem = inventory.items.find(x => x.inventory_item_id === selectedItemId && x.branch_id === selectedBranch)
  const keys = selectedItem && requestKeys[selectedItem.inventory_item_id]
  return <main className="min-w-0 px-5 py-8 sm:px-8"><div className="mx-auto max-w-7xl space-y-7">
    <header><h1 className="text-3xl font-extrabold text-[#17365d]">Inventory Administration</h1>
      <p className="mt-2 text-slate-600">View current stock, record branch inventory changes, and inspect movement integrity.</p></header>
    <section className={panel} aria-labelledby="branch-heading"><h2 id="branch-heading" className="text-xl font-bold text-[#17365d]">Branch selection</h2>
      <label htmlFor="inventory-branch" className="mt-3 block text-sm font-semibold">Inventory branch</label>
      <select id="inventory-branch" className={`${control} mt-1 sm:max-w-md`} value={selectedBranch ?? ''} onChange={e => { setSelectedItemId(null); router.push(url(e.target.value || null)) }}>
        <option value="">All branches</option>{inventory.branches.map(b => <option key={b.id} value={b.id}>{b.name} ({b.is_active ? 'active' : 'inactive'})</option>)}
      </select><p className="mt-2 text-sm text-slate-600">All branches is read only. Select one branch to change stock or thresholds.</p>
    </section>
    <section aria-label="Current inventory summary" className="grid gap-3 sm:grid-cols-3">
      {[
        ['Inventory balances', inventory.summary.balance_row_count],
        ['Low stock', inventory.summary.low_stock_count],
        ['Out of stock', inventory.summary.out_of_stock_count],
      ].map(([label, value]) => <article key={label} className={panel}><h2 className="text-sm font-semibold text-slate-600">{label}</h2>
        <p className="mt-2 text-3xl font-bold text-[#17365d]">{value}</p></article>)}
    </section>
    <section className={panel} aria-labelledby="balances-heading"><h2 id="balances-heading" className="text-xl font-bold text-[#17365d]">Current balances</h2>
      {inventory.items.length === 0 ? <p className="mt-4 text-slate-600">No inventory balances are available for this selection.</p> :
        <div className="mt-4 overflow-x-auto"><table className="min-w-full text-left text-sm"><thead className="bg-slate-50 text-slate-700"><tr>
          <th scope="col" className="p-3">Branch</th><th scope="col" className="p-3">Item</th><th scope="col" className="p-3">Category / unit</th>
          <th scope="col" className="p-3">Quantity</th><th scope="col" className="p-3">Minimum</th><th scope="col" className="p-3">Status</th>
          {selectedBranch && <th scope="col" className="p-3">Operation</th>}</tr></thead><tbody>{inventory.items.map(item => <tr key={`${item.branch_id}:${item.inventory_item_id}`} className="border-t border-slate-200 align-top">
            <td className="p-3">{item.branch_name}{!item.branch_is_active && <span className="block text-xs text-slate-500">Inactive branch</span>}</td>
            <td className="p-3 font-semibold">{item.display_name}<span className="block text-xs font-normal text-slate-500">{item.code} · {item.item_is_active ? 'Active' : 'Inactive'} · {item.item_is_provisional ? 'Provisional' : 'Final'}</span></td>
            <td className="p-3">{item.category}<span className="block text-xs text-slate-500">Base: {unit(item.base_unit)}{item.reporting_unit ? ` · Reporting: ${unit(item.reporting_unit)}` : ''}</span></td>
            <td className="p-3 tabular-nums">{number(item.quantity_on_hand)}</td><td className="p-3 tabular-nums">{number(item.minimum_threshold)}</td>
            <td className="p-3"><span className={`rounded-md px-2 py-1 text-xs font-semibold ${item.stock_status === 'out_of_stock' ? 'bg-red-50 text-red-950' : item.stock_status === 'low_stock' ? 'bg-amber-50 text-amber-950' : 'bg-emerald-50 text-emerald-950'}`}>{item.stock_status === 'out_of_stock' ? 'Out of stock' : item.stock_status === 'low_stock' ? 'Low stock' : 'In stock'}</span></td>
            {selectedBranch && <td className="p-3">{item.item_is_active && <button type="button" className="min-h-11 rounded-lg border border-teal-700 px-3 font-semibold text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700" onClick={() => setSelectedItemId(item.inventory_item_id)}>Manage</button>}</td>}
          </tr>)}</tbody></table></div>}
    </section>
    {selectedBranch && selectedItem && keys && selectedItem.item_is_active && <section className={panel} aria-labelledby="operation-heading">
      <h2 id="operation-heading" className="text-xl font-bold text-[#17365d]">Manage {selectedItem.display_name}</h2>
      <div className="my-4 flex flex-wrap gap-2" aria-label="Inventory operation">
        {(['restock', 'adjustment', 'threshold'] as const).map(op => <button key={op} type="button" aria-pressed={operation === op}
          className={`min-h-11 rounded-lg px-4 font-semibold focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 ${operation === op ? 'bg-[#dff3f0] text-[#123f5b]' : 'border border-slate-300 text-slate-700'}`} onClick={() => setOperation(op)}>{op === 'adjustment' ? 'Manual adjustment' : op === 'threshold' ? 'Minimum threshold' : 'Restock'}</button>)}
      </div>
      {operation === 'restock' ? <RestockForm key={`${selectedItem.inventory_item_id}:restock`} item={selectedItem} requestKey={keys.restock} /> :
        operation === 'adjustment' ? <AdjustmentForm key={`${selectedItem.inventory_item_id}:adjustment`} item={selectedItem} requestKey={keys.adjustment} /> :
          <ThresholdForm key={`${selectedItem.inventory_item_id}:threshold`} item={selectedItem} />}
    </section>}
    <section className={panel} aria-labelledby="ledger-heading"><h2 id="ledger-heading" className="text-xl font-bold text-[#17365d]">Inventory movement history</h2>
      <p className="mt-1 text-sm text-slate-600">Read only · newest first · 25 entries per page</p>
      {transactions.items.length === 0 ? <p className="mt-4 text-slate-600">No movements on this page.</p> : <div className="mt-4 overflow-x-auto"><table className="min-w-full text-left text-sm"><thead className="bg-slate-50"><tr>
        {['When', 'Branch / item', 'Movement', 'Before → after', 'Actor / source', 'Related record', 'Reason'].map(h => <th key={h} scope="col" className="p-3">{h}</th>)}</tr></thead><tbody>{transactions.items.map(t => <tr key={t.id} className="border-t border-slate-200 align-top">
          <td className="whitespace-nowrap p-3">{date(t.created_at)}</td><td className="p-3">{t.branch_name}<span className="block text-slate-600">{t.item_display_name} ({t.item_code}) · {unit(t.base_unit)}</span></td>
          <td className="p-3">{t.transaction_type.replaceAll('_', ' ')}<span className="block tabular-nums">{t.quantity_delta > 0 ? '+' : ''}{number(t.quantity_delta)}</span></td>
          <td className="whitespace-nowrap p-3 tabular-nums">{number(t.quantity_before)} → {number(t.quantity_after)}</td>
          <td className="p-3">{t.actor_source}{t.actor_display_name && <span className="block text-slate-600">{t.actor_display_name}</span>}</td>
          <td className="p-3 text-xs">{t.order_id && <span className="block">Order: {t.order_id}</span>}{t.release_record_id !== null && <span className="block">Release: {t.release_record_id}</span>}{!t.order_id && t.release_record_id === null && '—'}</td>
          <td className="p-3">{t.reason || '—'}</td></tr>)}</tbody></table></div>}
      <nav aria-label="Inventory movement pages" className="mt-4 flex items-center gap-3"><span className="text-sm text-slate-600">Page {transactions.current_page} of {Math.max(1, transactions.total_pages)} · {transactions.total_count} movements</span>
        {transactions.current_page > 1 && <Link className="rounded-lg border border-slate-300 px-3 py-2 focus-visible:ring-2 focus-visible:ring-teal-700" href={url(selectedBranch, transactions.current_page - 1)}>Previous page</Link>}
        {transactions.current_page < transactions.total_pages && <Link className="rounded-lg border border-slate-300 px-3 py-2 focus-visible:ring-2 focus-visible:ring-teal-700" href={url(selectedBranch, transactions.current_page + 1)}>Next page</Link>}</nav>
    </section>
    <section className={panel} aria-labelledby="reconciliation-heading"><h2 id="reconciliation-heading" className="text-xl font-bold text-[#17365d]">Ledger and balance reconciliation</h2>
      <p className="mt-1 text-sm text-slate-600">Read only integrity check. It does not change balances or ledger entries.</p>
      <div className="mt-4 grid gap-3 sm:grid-cols-3">{[
        ['Checked', reconciliation.summary.total_checked], ['Consistent', reconciliation.summary.consistent_count],
        ['Discrepancies', reconciliation.summary.discrepancy_count],
      ].map(([label, value]) => <div key={label} className="rounded-xl border border-slate-200 p-4"><h3 className="text-sm font-semibold">{label}</h3><p className="text-2xl font-bold tabular-nums">{value}</p></div>)}</div>
      {reconciliation.summary.discrepancy_count === 0 ? <p className="mt-4 text-sm text-slate-600">No discrepancies found in the selected balances.</p> :
        <div className="mt-4 overflow-x-auto"><table className="min-w-full text-left text-sm"><thead className="bg-slate-50"><tr><th scope="col" className="p-3">Branch / item</th><th scope="col" className="p-3">Balance</th><th scope="col" className="p-3">Ledger</th><th scope="col" className="p-3">Issues</th></tr></thead>
          <tbody>{reconciliation.items.filter(r => r.status === 'discrepancy').map(r => <tr key={`${r.branch_id}:${r.inventory_item_id}`} className="border-t border-slate-200"><td className="p-3">{r.branch_name} · {r.item_display_name} ({r.item_code}){!r.item_is_active && ' · inactive'}</td>
            <td className="p-3 tabular-nums">{number(r.quantity_on_hand)} {unit(r.base_unit)}</td><td className="p-3">{r.transaction_count} entries · {r.chain_break_count} chain breaks</td>
            <td className="p-3"><ul className="list-inside list-disc">{r.issues.map(issue => <li key={issue}>{issueLabel[issue]}</li>)}</ul></td></tr>)}</tbody></table></div>}
    </section>
  </div></main>
}
