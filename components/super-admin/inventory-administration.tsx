'use client'

import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { useActionState, useEffect, useRef, useState } from 'react'
import { useFormStatus } from 'react-dom'
import { StatusNotice } from '@/components/ui/status-notice'

import {
  adjustSuperAdminInventoryAction, adjustWithVerifiedPackagesAction, restockSuperAdminInventoryAction,
  updateSuperAdminInventoryThresholdAction,
  type InventoryActionState, type ThresholdActionState,
} from '../../app/super-admin/inventory/actions'
import type { InventoryBalance, InventoryWorkspace, ReconciliationIssue } from '../../lib/super-admin/inventory-administration'
import { inventoryThresholdPresentation } from '../../lib/inventory/unit-presentation'
import { InventoryOnHand, InventoryOnHandProvider, InventoryOnHandDetails } from '../inventory-on-hand'
import { PaginationControls } from './pagination-controls'
import { PackageReconciliationForm, PackageReconciliationProvider } from './package-reconciliation-form'
import { SUPER_ADMIN_STAT_CARD_SURFACE, SUPER_ADMIN_STAT_ICON } from './stat-card-styles'
import { SupplierProcurement, QuickSupplierReplenishment } from './supplier-procurement'
import { AdjustmentPackageEvidence } from './adjustment-package-evidence'
import { StatusBadge } from './status-badge'

const control = 'min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const button = 'min-h-11 rounded-lg bg-teal-700 px-4 py-2 font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50'
const panel = 'rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6'
const CURRENT_BALANCES_PAGE_SIZE = 10
const issueLabel: Record<ReconciliationIssue, string> = {
  nonzero_balance_without_ledger: 'Nonzero balance without a ledger entry',
  nonzero_ledger_start: 'First ledger entry did not start at zero',
  ledger_chain_break: 'Ledger entries do not form a continuous chain',
  current_balance_mismatch: 'Latest ledger balance differs from current stock',
}
const number = (v: number) => new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 }).format(v)
const unit = (v: string) => v === 'pack' ? 'package' : v.replaceAll('_', ' ')
const humanLabel = (v: string) => unit(v).replace(/\b\w/g, character => character.toUpperCase())
export function thresholdPresentation(item: Pick<InventoryBalance, 'minimum_threshold' | 'base_unit' | 'reporting_unit' | 'units_per_reporting_unit' | 'threshold_intent'>): string {
  if (!item.reporting_unit || item.reporting_unit === item.base_unit) return `${number(item.minimum_threshold)} ${unit(item.base_unit)}`
  return inventoryThresholdPresentation({ baseUnit: item.base_unit, reportingUnit: item.reporting_unit,
    unitsPerReportingUnit: item.units_per_reporting_unit, minimumThreshold: item.minimum_threshold, thresholdIntent: item.threshold_intent })
}
function onHandItem(item: InventoryBalance) {
  return { code: item.code, baseUnit: item.base_unit, reportingUnit: item.reporting_unit,
    quantityOnHand: item.quantity_on_hand, logicalBottles: item.logical_bottles, logicalPackages: item.logical_packages,
    logicalPhotoPaper: item.logical_photo_paper, physicalPackageDetails: item.physical_package_details }
}

const date = (v: string) => new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(v))
const url = (branch: string | null, page = 1) => `/super-admin/inventory${branch ? `?branch=${encodeURIComponent(branch)}&page=${page}` : page > 1 ? `?page=${page}` : ''}`
function scaled(text: string): bigint | null {
  const match = /^(\d+)(?:\.(\d{1,4}))?$/.exec(text)
  return match ? BigInt(match[1]) * BigInt(10000) + BigInt((match[2] ?? '').padEnd(4, '0') || '0') : null
}
export function thresholdInputValue(item: Pick<InventoryBalance, 'minimum_threshold' | 'base_unit' | 'reporting_unit' | 'units_per_reporting_unit'>, selectedUnit: string): string {
  if (selectedUnit === item.base_unit) return String(item.minimum_threshold)
  if (!item.reporting_unit || selectedUnit !== item.reporting_unit) return ''
  const base = scaled(String(item.minimum_threshold))
  const conversion = scaled(String(item.units_per_reporting_unit))
  if (base === null || conversion === null || conversion <= BigInt(0) || base % conversion !== BigInt(0)) return ''
  return String(base / conversion)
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

function RestockForm({ item, instanceId, requestKey, onSuccess }: { item: InventoryBalance; instanceId: string; requestKey: string; onSuccess: (message: string) => void }) {
  const initial: InventoryActionState = { status: 'idle', message: '', idempotencyKey: requestKey }
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const submitRestock = async (previousState: InventoryActionState, formData: FormData) => {
    const result = await restockSuperAdminInventoryAction(previousState, formData)
    if (result.status === 'success') onSuccess(result.message)
    return result
  }
  const [state, action, pending] = useActionState(submitRestock, initial)
  const [quantity, setQuantity] = useState('')
  const selectedUnit = item.reporting_unit ?? item.base_unit
  const preview = basePreview(quantity, selectedUnit, item)
  const confirmationPreview = preview === 'More than four base-unit decimal places' ? null : preview
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) { confirmedSubmission.current = false; return }
    event.preventDefault()
    dialogRef.current?.showModal()
  }
  const confirmRestock = () => { dialogRef.current?.close(); confirmedSubmission.current = true; formRef.current?.requestSubmit() }
  return <form ref={formRef} action={action} onSubmit={requestConfirmation} className="space-y-4" aria-busy={pending}>
    <input type="hidden" name="branch_id" value={item.branch_id} /><input type="hidden" name="inventory_item_id" value={item.inventory_item_id} />
    <input type="hidden" name="idempotency_key" value={state.idempotencyKey} />
    <input type="hidden" name="expected_restock_unit" value={selectedUnit} />
    <input type="hidden" name="expected_base_unit" value={item.base_unit} />
    <input type="hidden" name="expected_conversion" value={String(item.units_per_reporting_unit)} />
    <h3 className="text-lg font-bold text-[#17365d]">Restock {item.display_name}</h3>
    <p className="text-sm text-slate-600">Adds physically received stock to the recorded balance. This does not overwrite the balance.</p>
    <div className="grid gap-3 sm:grid-cols-2"><label className="block text-sm font-semibold">Quantity
      <input className={`${control} mt-1`} name="quantity" type="number" min={1} max={9999999999} step={1} inputMode="numeric" required value={quantity} onChange={e => setQuantity(e.target.value)} placeholder="0" />
    </label><div className="block text-sm font-semibold">Restock unit
      <span className="mt-1 flex min-h-11 items-center rounded-lg border border-slate-300 bg-slate-50 px-3">{humanLabel(selectedUnit)}</span>
    </div></div>
    {item.reporting_unit && <p className="text-sm text-slate-600">1 {unit(item.reporting_unit)} = {number(item.units_per_reporting_unit)} {unit(item.base_unit)}.</p>}
    {preview && <p className="text-sm font-semibold text-teal-800">Base quantity to add: {preview}</p>}
    <label className="block text-sm font-semibold">Note (optional)<textarea className={`${control} mt-1`} name="reason" maxLength={200} rows={2} /></label>
    <Submit>Record restock</Submit><Feedback state={state} />
    <dialog ref={dialogRef} aria-labelledby={`${instanceId}-restock-title`} aria-describedby={`${instanceId}-restock-description`} onCancel={event => { if (pending) event.preventDefault() }} className="m-auto w-[min(30rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h4 id={`${instanceId}-restock-title`} className="text-lg font-extrabold text-[#17365d]">Record this restock?</h4><p className="mt-3 font-semibold text-slate-800">{item.display_name}</p><p id={`${instanceId}-restock-description`} className="mt-2 text-sm leading-6 text-slate-600">This will add {quantity || 'the entered quantity'} {unit(selectedUnit)} to this item&apos;s stock{confirmationPreview ? ` (${confirmationPreview} in base units)` : ''} and record the inventory movement.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmRestock} disabled={pending} className={button}>Confirm restock</button></div></dialog>
  </form>
}
function AdjustmentForm({ item, instanceId, requestKey, onSuccess }: { item: InventoryBalance; instanceId: string; requestKey: string; onSuccess: (message: string) => void }) {
  const initial: InventoryActionState = { status: 'idle', message: '', idempotencyKey: requestKey }
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const [confirmation, setConfirmation] = useState({ direction: 'increase', quantity: '', reason: '', adjustmentUnit: item.base_unit })
  const [direction, setDirection] = useState('increase')
  const [adjustmentUnit, setAdjustmentUnit] = useState(item.base_unit)
  const [adjustmentQuantity, setAdjustmentQuantity] = useState('')
  const [packageEvidenceValid, setPackageEvidenceValid] = useState(false)
  const [reconciliationId] = useState(() => crypto.randomUUID())
  const trackedPackages = item.unit_contract_version === 1 && item.logical_packages?.contract_version === 1
  const trackedPhotoPaper = item.logical_photo_paper?.contract_version === 1
  const eligiblePackages = trackedPackages && item.logical_packages?.status === 'verified'
  const blockedPackages = trackedPackages && !eligiblePackages || trackedPhotoPaper
  const submitAdjustment = async (previousState: InventoryActionState, formData: FormData) => {
    const result = formData.get('verified_packages') === 'yes'
      ? await adjustWithVerifiedPackagesAction(previousState, formData)
      : await adjustSuperAdminInventoryAction(previousState, formData)
    if (result.status === 'success') onSuccess(result.message)
    return result
  }
  const [state, action, pending] = useActionState(submitAdjustment, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (blockedPackages || eligiblePackages && !packageEvidenceValid) { event.preventDefault(); return }
    if (confirmedSubmission.current) { confirmedSubmission.current = false; return }
    event.preventDefault()
    const formData = new FormData(event.currentTarget)
    setConfirmation({ direction: String(formData.get('direction') ?? 'increase'), quantity: String(formData.get('quantity') ?? ''), reason: String(formData.get('reason') ?? ''), adjustmentUnit: String(formData.get('adjustment_unit') ?? '') })
    dialogRef.current?.showModal()
  }
  const confirmAdjustment = () => { dialogRef.current?.close(); confirmedSubmission.current = true; formRef.current?.requestSubmit() }
  return <form ref={formRef} action={action} onSubmit={requestConfirmation} className="space-y-4" aria-busy={pending}>
    <input type="hidden" name="branch_id" value={item.branch_id} /><input type="hidden" name="inventory_item_id" value={item.inventory_item_id} />
    <input type="hidden" name="idempotency_key" value={state.idempotencyKey} />
    {eligiblePackages && <><input type="hidden" name="verified_packages" value="yes" />
      <input type="hidden" name="package_reconciliation_id" value={reconciliationId} /></>}
    <h3 className="text-lg font-bold text-[#17365d]">Correct {item.display_name}</h3>
    <p className="text-sm text-slate-600">Use a manual adjustment to correct a recorded balance. Use Restock for routine stock additions.</p>
    <div className="grid gap-3 sm:grid-cols-2"><label className="block text-sm font-semibold">Direction
      <span className="relative mt-1 block"><select className={`${control} appearance-none pr-10`} name="direction" value={direction} onChange={event => setDirection(event.target.value)}><option value="increase">Increase</option><option value="decrease">Decrease</option></select><span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-3 flex items-center text-slate-500"><svg viewBox="0 0 20 20" fill="currentColor" className="size-4"><path fillRule="evenodd" d="M5.22 7.22a.75.75 0 0 1 1.06 0L10 10.94l3.72-3.72a.75.75 0 1 1 1.06 1.06l-4.25 4.25a.75.75 0 0 1-1.06 0L5.22 8.28a.75.75 0 0 1 0-1.06Z" clipRule="evenodd" /></svg></span></span>
    </label><label className="block text-sm font-semibold">Adjustment unit
      <select className={`${control} mt-1 order-select`} name="adjustment_unit" value={adjustmentUnit} onChange={event => setAdjustmentUnit(event.target.value)}>
        <option value={item.base_unit}>{humanLabel(item.base_unit)}</option>
        {item.reporting_unit && item.reporting_unit !== item.base_unit ? <option value={item.reporting_unit}>{humanLabel(item.reporting_unit)}</option> : null}
      </select>
    </label><label className="block text-sm font-semibold">Quantity
      <input className={`${control} mt-1`} name="quantity" type="number" min={1} max={9999999999} step={1} inputMode="numeric" required placeholder="0" value={adjustmentQuantity} onChange={event => setAdjustmentQuantity(event.target.value)} />
    </label></div>
    <label className="block text-sm font-semibold">Reason (required)<textarea className={`${control} mt-1`} name="reason" maxLength={200} required rows={2} /></label>
    {eligiblePackages && <p className="text-sm font-semibold text-teal-800">Physical package evidence is required for this adjustment. Check actual packages before confirming; stock-only changes would lose verification.</p>}
    {blockedPackages && <p role="alert" className="text-sm font-semibold text-amber-900">This physical inventory needs an exact package count before adjustment. Use Verify Existing Packages. Photo paper requires its separate physical-count contract; stock-only adjustment is disabled.</p>}
    {eligiblePackages && <AdjustmentPackageEvidence key={`${item.inventory_item_id}:${direction}:${adjustmentQuantity}:${adjustmentUnit}`} item={item}
      direction={direction} quantity={adjustmentQuantity} adjustmentUnit={adjustmentUnit}
      onValidityChange={setPackageEvidenceValid}/>}
    <button type="submit" disabled={pending || blockedPackages || eligiblePackages && !packageEvidenceValid}
      className={button}>{pending ? 'Saving…' : 'Record correction'}</button><Feedback state={state} />
    <dialog ref={dialogRef} aria-labelledby={`${instanceId}-adjustment-title`} aria-describedby={`${instanceId}-adjustment-description`} onCancel={event => { if (pending) event.preventDefault() }} className="m-auto w-[min(30rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h4 id={`${instanceId}-adjustment-title`} className="text-lg font-extrabold text-[#17365d]">Record this inventory correction?</h4><p className="mt-3 font-semibold text-slate-800">{item.display_name}</p><p id={`${instanceId}-adjustment-description`} className="mt-2 text-sm leading-6 text-slate-600">This will {confirmation.direction === 'decrease' ? 'decrease' : 'increase'} stock by {confirmation.quantity || 'the entered quantity'} {unit(confirmation.adjustmentUnit)} and record the correction in inventory movement history.</p><p className="mt-3 rounded-lg bg-slate-50 px-3 py-2 text-sm text-slate-600"><span className="font-semibold text-slate-700">Reason:</span> {confirmation.reason}</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmAdjustment} disabled={pending} className={button}>Confirm correction</button></div></dialog>
  </form>
}
function ThresholdForm({ item, instanceId, onSuccess }: { item: InventoryBalance; instanceId: string; onSuccess: (message: string) => void }) {
  const initial: ThresholdActionState = { status: 'idle', message: '' }
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const selectedUnit = item.reporting_unit ?? item.base_unit
  const exactCurrent = thresholdInputValue(item, selectedUnit)
  const [target, setTarget] = useState(exactCurrent)
  const [confirmedUnit, setConfirmedUnit] = useState(selectedUnit)
  const submitThreshold = async (previousState: ThresholdActionState, formData: FormData) => {
    const result = await updateSuperAdminInventoryThresholdAction(previousState, formData)
    if (result.status === 'success') onSuccess(result.message)
    return result
  }
  const [state, action, pending] = useActionState(submitThreshold, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) { confirmedSubmission.current = false; return }
    event.preventDefault()
    const formData = new FormData(event.currentTarget)
    setTarget(String(formData.get('target_threshold') ?? ''))
    setConfirmedUnit(String(formData.get('threshold_unit') ?? ''))
    dialogRef.current?.showModal()
  }
  const confirmThreshold = () => { dialogRef.current?.close(); confirmedSubmission.current = true; formRef.current?.requestSubmit() }
  return <form ref={formRef} action={action} onSubmit={requestConfirmation} className="space-y-4" aria-busy={pending}>
    <input type="hidden" name="branch_id" value={item.branch_id} /><input type="hidden" name="inventory_item_id" value={item.inventory_item_id} />
    <input type="hidden" name="expected_threshold" value={item.minimum_threshold} />
    <input type="hidden" name="expected_base_unit" value={item.base_unit} />
    <input type="hidden" name="expected_reporting_unit" value={item.reporting_unit ?? ''} />
    <input type="hidden" name="expected_conversion" value={item.units_per_reporting_unit} />
    <h3 className="text-lg font-bold text-[#17365d]">Minimum threshold for {item.display_name}</h3>
    <p className="text-sm text-slate-600">Current threshold: {thresholdPresentation(item)}. Low stock means quantity on hand is less than or equal to this threshold.</p>
    <input type="hidden" name="threshold_unit" value={selectedUnit} />
    <p className="text-sm font-semibold">Threshold unit: {humanLabel(selectedUnit)}{selectedUnit === item.base_unit ? ' (Base)' : ' (Reporting/Package)'}</p>
    {exactCurrent === '' && <p className="text-sm text-amber-800">The stored threshold is not a whole {unit(selectedUnit)}. Enter a new whole {unit(selectedUnit)} value; the stored Base threshold will remain unchanged until you confirm.</p>}
    <label className="block text-sm font-semibold">New threshold ({unit(selectedUnit)})
      <input className={`${control} mt-1`} name="target_threshold" type="number" min={0} max={9999999999} step={1} inputMode="numeric" required value={target} onChange={event => setTarget(event.target.value)} />
    </label>
    <Submit>Update threshold</Submit><Feedback state={state} />
    <dialog ref={dialogRef} aria-labelledby={`${instanceId}-threshold-title`} aria-describedby={`${instanceId}-threshold-description`} onCancel={event => { if (pending) event.preventDefault() }} className="m-auto w-[min(30rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h4 id={`${instanceId}-threshold-title`} className="text-lg font-extrabold text-[#17365d]">Update minimum threshold?</h4><p className="mt-3 font-semibold text-slate-800">{item.display_name}</p><p id={`${instanceId}-threshold-description`} className="mt-2 text-sm leading-6 text-slate-600">This will change the minimum threshold from {thresholdPresentation(item)} to {target || 'the entered value'} {unit(confirmedUnit)}. The current stock quantity will not change.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmThreshold} disabled={pending} className={button}>Confirm update</button></div></dialog>
  </form>
}

function StockStatusBadge({ status }: { status: InventoryBalance['stock_status'] }) {
  const text = status === 'in_stock' ? 'In stock' : status === 'low_stock' ? 'Low stock' : 'Out of stock'
  return <StatusBadge tone={status === 'in_stock' ? 'emerald' : status === 'low_stock' ? 'amber' : 'red'}>{text}</StatusBadge>
}

function SummaryIcon({ kind }: { kind: 'inventory' | 'warning' | 'critical' }) {
  if (kind === 'inventory') return <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" className="size-5"><path strokeLinecap="round" strokeLinejoin="round" d="m21 8-9 5-9-5m18 0-9-5-9 5m18 0v8l-9 5-9-5V8m9 5v8" /></svg>
  if (kind === 'warning') return <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" className="size-5"><path strokeLinecap="round" strokeLinejoin="round" d="M12 9v4m0 4h.01M10.3 3.8 2.2 18a1.5 1.5 0 0 0 1.3 2.25h17a1.5 1.5 0 0 0 1.3-2.25L13.7 3.8a1.96 1.96 0 0 0-3.4 0Z" /></svg>
  return <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" className="size-5"><circle cx="12" cy="12" r="9" /><path strokeLinecap="round" d="M12 7.5v5m0 4h.01" /></svg>
}

function ItemState({ item }: { item: InventoryBalance }) {
  if (item.item_is_active && !item.item_is_provisional) return null
  return <div className="mt-1 flex flex-wrap items-center gap-1.5">{!item.item_is_active ? <span className="rounded-full bg-slate-100 px-2 py-0.5 text-[0.7rem] font-semibold text-slate-600">Inactive / history</span> : null}{item.item_is_provisional ? <span className="rounded-full bg-amber-50 px-2 py-0.5 text-[0.7rem] font-semibold text-amber-800">Provisional</span> : null}</div>
}

function ManagementPanel({ item, panelId, operation, requestKeys, onOperationChange, onClose, onSuccess }: {
  item: InventoryBalance
  panelId: string
  operation: 'restock' | 'adjustment' | 'threshold' | 'packages'
  requestKeys: { restock: string; adjustment: string }
  onOperationChange: (operation: 'restock' | 'adjustment' | 'threshold' | 'packages') => void
  onClose: () => void
  onSuccess: (message: string) => void
}) {
  return <div id={panelId} className="bg-slate-50 px-4 py-4 sm:px-5 sm:py-5"><div className="flex flex-wrap items-start justify-between gap-3"><div><h3 className="text-lg font-bold text-[#17365d]">Manage {item.display_name}</h3><p className="mt-1 text-sm text-slate-500">Choose one inventory operation.</p></div><button type="button" onClick={onClose} className="min-h-9 rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">Close</button></div>
    <div className="my-4 flex flex-wrap gap-2" aria-label="Inventory operation">
      {(['restock', 'adjustment', 'threshold'] as const).map(op => <button key={op} type="button" aria-pressed={operation === op}
        className={`min-h-11 rounded-lg px-4 font-semibold focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 ${operation === op ? 'bg-[#dff3f0] text-[#123f5b]' : 'border border-slate-300 text-slate-700'}`} onClick={() => onOperationChange(op)}>{op === 'adjustment' ? 'Manual adjustment' : op === 'threshold' ? 'Minimum threshold' : 'Restock'}</button>)}
    </div>
    {item.logical_packages || item.logical_photo_paper ? <div className="mb-4 text-sm text-slate-600"><button type="button" aria-pressed={operation === 'packages'} onClick={() => onOperationChange('packages')} className="min-h-10 rounded px-2 font-semibold text-teal-800 underline underline-offset-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">Verify Existing Packages</button><span className="block sm:inline"> Confirm a physical count without changing stock.</span></div> : null}
    <div className="max-w-2xl rounded-lg bg-white p-4 ring-1 ring-inset ring-slate-200 sm:p-5">{operation === 'restock' ? <RestockForm key={`${item.inventory_item_id}:restock`} item={item} instanceId={panelId} requestKey={requestKeys.restock} onSuccess={onSuccess} /> :
      operation === 'adjustment' ? <AdjustmentForm key={`${item.inventory_item_id}:adjustment`} item={item} instanceId={panelId} requestKey={requestKeys.adjustment} onSuccess={onSuccess} /> :
        operation === 'packages' ? <PackageReconciliationForm key={`${item.inventory_item_id}:packages`} item={item} requestKey={requestKeys.restock} onSuccess={onSuccess} /> :
        <ThresholdForm key={`${item.inventory_item_id}:threshold`} item={item} instanceId={panelId} onSuccess={onSuccess} />}</div>
  </div>
}


export function groupInventoryBalances(items: InventoryBalance[]) {
  const labels: Record<string, string> = {
    paper: 'Paper & Print Media', ink_toner: 'Ink & Toner', photo_paper: 'Photo Paper',
    lamination: 'Lamination', finishing: 'Finishing Materials', tarpaulin: 'Tarpaulin Materials', binding: 'Binding',
  }
  const order = Object.keys(labels)
  const groups = new Map<string, { key: string; label: string; items: InventoryBalance[] }>()
  for (const item of items) {
    const key = !item.item_is_active ? 'history' : item.code === 'lamination_unit' ? 'lamination' : item.category
    const group = groups.get(key) ?? { key, label: key === 'history' ? 'Unavailable / Inactive / History' : labels[key] ?? humanLabel(key), items: [] }
    group.items.push(item)
    groups.set(key, group)
  }
  const rank = (key: string) => key === 'history' ? Number.MAX_SAFE_INTEGER : order.includes(key) ? order.indexOf(key) : order.length
  return [...groups.values()].sort((a, b) => rank(a.key) - rank(b.key) || a.label.localeCompare(b.label))
}

export function InventoryAdministration({ workspace, requestKeys }: {
  workspace: InventoryWorkspace; requestKeys: Record<string, { restock: string; adjustment: string }>
}) {
  return <PackageReconciliationProvider><InventoryAdministrationContent workspace={workspace} requestKeys={requestKeys} /></PackageReconciliationProvider>
}

function InventoryAdministrationContent({ workspace, requestKeys }: {
  workspace: InventoryWorkspace; requestKeys: Record<string, { restock: string; adjustment: string }>
}) {
  const router = useRouter()
  const { inventory, transactions, reconciliation } = workspace
  const selectedBranch = inventory.selected_branch_id
  const [selectedItemId, setSelectedItemId] = useState<string | null>(null)
  const [operation, setOperation] = useState<'restock' | 'adjustment' | 'threshold' | 'packages'>('restock')
  const [feedback, setFeedback] = useState<string | null>(null)
  const [balancesPage, setBalancesPage] = useState(1)
  const [stockFilter, setStockFilter] = useState<'low_stock' | 'out_of_stock' | null>(null)
  const [procurementOpen, setProcurementOpen] = useState(false)
  const [quickReplenishmentOpen, setQuickReplenishmentOpen] = useState(false)
  const balancesRef = useRef<HTMLElement>(null)
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 5000)
    return () => window.clearTimeout(timeout)
  }, [feedback])
  const selectedBranchName = inventory.branches.find(branch => branch.id === selectedBranch)?.name
  const allItems = groupInventoryBalances(inventory.items).flatMap(group => group.items)
  const filteredItems = stockFilter ? allItems.filter(item => item.item_is_active &&
    item.stock_status === stockFilter) : allItems
  const balancesPageCount = Math.max(1, Math.ceil(filteredItems.length / CURRENT_BALANCES_PAGE_SIZE))
  const currentBalancesPage = Math.min(balancesPage, balancesPageCount)
  const visibleItems = filteredItems.slice((currentBalancesPage - 1) * CURRENT_BALANCES_PAGE_SIZE, currentBalancesPage * CURRENT_BALANCES_PAGE_SIZE)
  const visibleGroups = groupInventoryBalances(visibleItems)
  const procurementItems = inventory.items.filter(item => item.item_is_active && item.branch_is_active)
  const quickReplenishmentItems = procurementItems.filter(item => selectedBranch && item.branch_id === selectedBranch && item.stock_status === stockFilter)
  const lowStockCount = inventory.items.filter(item => item.item_is_active && item.stock_status === 'low_stock').length
  const complete = (message: string) => { setSelectedItemId(null); setFeedback(message) }
  const manage = (item: InventoryBalance, panelId: string) => item.item_is_active ? <button type="button" aria-expanded={selectedItemId === item.inventory_item_id} aria-controls={panelId} className="min-h-9 whitespace-nowrap rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none transition-colors hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2" onClick={() => { setFeedback(null); setSelectedItemId(item.inventory_item_id); setOperation('restock') }}>Manage</button> : <span className="text-xs text-slate-400">Unavailable</span>
  return <main className="min-w-0 px-4 py-7 sm:px-8 sm:py-8"><div className="mx-auto max-w-7xl space-y-6">
    <header className="flex flex-wrap items-start justify-between gap-3"><div><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Inventory Administration</h1>
      <p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600 sm:text-base">View current stock, record branch inventory changes, and inspect movement integrity.</p></div>
      <button type="button" onClick={() => setProcurementOpen(previous => !previous)} aria-expanded={procurementOpen}
        className="inline-flex min-h-11 items-center gap-2 rounded-md bg-slate-950 px-4 py-2 text-sm font-semibold text-white hover:bg-slate-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">
        <svg viewBox="0 0 24 24" aria-hidden="true" className="size-4" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 7 9 6 9-6"/></svg>
        Contact Supplier
      </button></header>
    {procurementOpen && <div className="max-w-2xl">
      <SupplierProcurement key={selectedBranch ?? 'all-branches'} selectedBranchId={selectedBranch} branches={inventory.branches.filter(branch => branch.is_active)}
        items={procurementItems} onClose={() => setProcurementOpen(false)} />
    </div>}
    {feedback ? <StatusNotice tone="success" className="font-medium">{feedback}</StatusNotice> : null}
    <section className="rounded-xl border border-slate-200 bg-white px-4 py-4 shadow-sm sm:px-5" aria-labelledby="branch-heading"><div className="grid gap-3 md:grid-cols-[minmax(16rem,24rem)_minmax(0,1fr)] md:items-end md:gap-6"><div><h2 id="branch-heading" className="text-sm font-bold text-[#17365d]">Branch scope</h2>
      <label htmlFor="inventory-branch" className="sr-only">Inventory branch</label><span className="relative mt-2 block"><select id="inventory-branch" className={`${control} appearance-none pr-10`} value={selectedBranch ?? ''} onChange={e => { setSelectedItemId(null); setFeedback(null); setBalancesPage(1); setStockFilter(null); setProcurementOpen(false); setQuickReplenishmentOpen(false); router.push(url(e.target.value || null)) }}>
        <option value="">All branches</option>{inventory.branches.map(b => <option key={b.id} value={b.id}>{b.name} ({b.is_active ? 'active' : 'inactive'})</option>)}</select><span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-3 flex items-center text-slate-500"><svg viewBox="0 0 20 20" fill="currentColor" className="size-4"><path fillRule="evenodd" d="M5.22 7.22a.75.75 0 0 1 1.06 0L10 10.94l3.72-3.72a.75.75 0 1 1 1.06 1.06l-4.25 4.25a.75.75 0 0 1-1.06 0L5.22 8.28a.75.75 0 0 1 0-1.06Z" clipRule="evenodd" /></svg></span></span></div>
      <div className="flex min-w-0 items-start gap-3 rounded-lg border border-sky-100 bg-sky-50/70 px-3.5 py-3 text-slate-700"><span aria-hidden="true" className="mt-0.5 flex size-5 shrink-0 items-center justify-center rounded-full bg-sky-100 text-xs font-bold text-sky-800">i</span><div className="min-w-0"><p className="text-sm font-semibold text-[#17365d]">{selectedBranch ? 'Branch selected' : 'All branches selected'}</p><p className="mt-0.5 text-sm leading-5 text-slate-600">{selectedBranch ? `Inventory management is enabled for ${selectedBranchName ?? 'the selected branch'}.` : 'Inventory data is displayed across all branches. Select a specific branch to manage inventory.'}</p></div></div></div>
    </section>
    <section aria-label="Current inventory summary" className="grid gap-3 sm:grid-cols-3">
      {[
        { label: 'Inventory Items', value: inventory.summary.balance_row_count, detail: 'Inventory records', kind: 'inventory' as const, rail: 'bg-teal-600', iconClass: 'bg-teal-50 text-teal-700 ring-teal-100 group-hover:bg-teal-100 group-hover:ring-teal-200' },
        { label: 'Low Stock', value: lowStockCount, detail: 'Items requiring attention', kind: 'warning' as const, rail: 'bg-amber-500', iconClass: 'bg-amber-50 text-amber-800 ring-amber-200 group-hover:bg-amber-100 group-hover:ring-amber-300' },
        { label: 'Out of Stock', value: inventory.summary.out_of_stock_count, detail: 'Items currently unavailable', kind: 'critical' as const, rail: 'bg-red-500', iconClass: 'bg-red-50 text-red-700 ring-red-200 group-hover:bg-red-100 group-hover:ring-red-300' },
      ].map(card => {
        const content = <><span className="flex items-center justify-between gap-3"><span className="flex min-w-0 items-center gap-2.5"><span aria-hidden="true" className={`h-6 w-1 shrink-0 rounded-full ${card.rail}`}/><span className="text-sm font-semibold text-slate-700">{card.label}</span></span><span className={`flex size-9 items-center justify-center rounded-lg ${SUPER_ADMIN_STAT_ICON} ${card.iconClass}`}><SummaryIcon kind={card.kind} /></span></span>
          <span className="mt-3 block text-3xl font-extrabold tabular-nums text-[#17365d]">{card.value}</span><span className="mt-auto block pt-1 text-xs font-medium text-slate-600">{card.detail}</span></>
        if (card.kind === 'inventory') return <button key={card.label} type="button" aria-pressed={stockFilter === null}
          onClick={() => { setStockFilter(null); setQuickReplenishmentOpen(false); setBalancesPage(1); setSelectedItemId(null); balancesRef.current?.scrollIntoView({ behavior: 'smooth', block: 'start' }) }}
          className={`${SUPER_ADMIN_STAT_CARD_SURFACE} group min-h-32 px-5 py-4 text-left transition hover:border-teal-400 hover:shadow-md focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 ${stockFilter === null ? 'ring-2 ring-teal-700' : ''}`}>{content}</button>
        const filter = card.kind === 'warning' ? 'low_stock' : 'out_of_stock'
        return <button key={card.label} type="button" aria-pressed={stockFilter === filter}
          onClick={() => { setStockFilter(current => current === filter ? null : filter); setQuickReplenishmentOpen(false); setBalancesPage(1); setSelectedItemId(null); balancesRef.current?.scrollIntoView({ behavior: 'smooth', block: 'start' }) }}
          className={`${SUPER_ADMIN_STAT_CARD_SURFACE} group min-h-32 px-5 py-4 text-left transition hover:border-teal-400 hover:shadow-md focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 ${stockFilter === filter ? 'ring-2 ring-teal-700' : ''}`}>
          {content}
        </button>
      })}
    </section>
    <section ref={balancesRef} className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm" aria-labelledby="balances-heading"><div className="border-b border-slate-200 px-4 py-4 sm:px-5"><h2 id="balances-heading" className="text-xl font-bold text-[#17365d]">Current balances</h2><p className="mt-1 text-sm text-slate-500">{selectedBranchName ? `${selectedBranchName} inventory balances and stock status.` : 'Consolidated inventory balances and stock status across all branches.'}</p></div>
    {selectedBranch && stockFilter && <div className="space-y-3 border-b border-slate-200 px-4 py-3 sm:px-5">
      <button type="button" aria-expanded={quickReplenishmentOpen}
        onClick={() => setQuickReplenishmentOpen(previous => !previous)}
        className="inline-flex min-h-9 items-center gap-2 rounded-md border border-slate-300 bg-white px-3 py-2 text-sm font-medium text-teal-800 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">
        Contact Supplier — {stockFilter === 'low_stock' ? 'Low Stock' : 'Out of Stock'}
      </button>
      {quickReplenishmentOpen && <QuickSupplierReplenishment key={selectedBranch + stockFilter}
        branchName={selectedBranchName ?? 'Selected branch'}
        items={quickReplenishmentItems} onClose={() => setQuickReplenishmentOpen(false)} />}
    </div>}
      {filteredItems.length === 0 ? <div className="px-5 py-10 text-center"><p className="font-semibold text-slate-700">No inventory balances match this selection.</p></div> : <>{visibleGroups.map(group => <details key={group.key} open={group.key !== 'history'} className="border-t border-slate-200 first:border-t-0"><summary className="order-disclosure cursor-pointer rounded px-4 py-4 text-sm font-bold text-[#17365d] outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-teal-700 sm:px-5">{group.label}</summary><div className="hidden overflow-x-auto lg:block"><table className="w-full min-w-[58rem] table-fixed text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500"><tr>
          {!selectedBranch && <th scope="col" className="w-[16%] px-5 py-3 font-semibold">Branch</th>}<th scope="col" className={`${selectedBranch ? 'w-[32%]' : 'w-[28%]'} px-5 py-3 font-semibold`}>Item</th>
          <th scope="col" className={`${selectedBranch ? 'w-[26%]' : 'w-[24%]'} px-5 py-3 font-semibold`}>On Hand</th><th scope="col" className={`${selectedBranch ? 'w-[14%]' : 'w-[16%]'} px-5 py-3 font-semibold`}>Minimum</th><th scope="col" className={`${selectedBranch ? 'w-[14%]' : 'w-[16%]'} px-5 py-3 font-semibold`}>Status</th>
          {selectedBranch && <th scope="col" className="w-[14%] px-5 py-3 font-semibold">Action</th>}</tr></thead><tbody className="divide-y divide-slate-200">{group.items.map(item => <InventoryOnHandProvider key={`${item.branch_id}:${item.inventory_item_id}`}><tr className="align-middle transition-colors hover:bg-slate-50/60">
            {!selectedBranch && <td className="px-5 py-3.5"><span className="font-medium text-slate-800">{item.branch_name}</span>{!item.branch_is_active && <span className="mt-1 block text-xs text-slate-500">Inactive branch</span>}</td>}
            <td className="px-5 py-3.5"><p className="font-bold text-[#17365d]">{item.display_name}</p><ItemState item={item} /></td>
            <td className="px-5 py-3.5"><InventoryOnHand item={onHandItem(item)} /></td><td className="px-5 py-3.5"><span className="break-words font-semibold tabular-nums text-slate-700">{thresholdPresentation(item)}</span></td>
            <td className="px-5 py-3.5">{item.item_is_active ? <StockStatusBadge status={item.stock_status} /> : <span className="text-xs text-slate-500">History</span>}</td>{selectedBranch && <td className="px-5 py-3.5">{manage(item, `inventory-management-desktop-${item.inventory_item_id}`)}</td>}
          </tr><InventoryOnHandDetails item={onHandItem(item)} tableColumns={5} />{selectedBranch && selectedItemId === item.inventory_item_id && requestKeys[item.inventory_item_id] ? <tr><td colSpan={5} className="p-0"><ManagementPanel item={item} panelId={`inventory-management-desktop-${item.inventory_item_id}`} operation={operation} requestKeys={requestKeys[item.inventory_item_id]} onOperationChange={setOperation} onClose={() => setSelectedItemId(null)} onSuccess={complete} /></td></tr> : null}</InventoryOnHandProvider>)}</tbody></table></div><div className="divide-y divide-slate-200 lg:hidden">{group.items.map(item => <InventoryOnHandProvider key={`${item.branch_id}:${item.inventory_item_id}`}><article><div className="px-4 py-4 sm:px-5"><div className="flex flex-wrap items-start justify-between gap-3"><div className="min-w-0"><p className="font-bold text-[#17365d]">{item.display_name}</p><ItemState item={item} /></div>{item.item_is_active ? <StockStatusBadge status={item.stock_status} /> : <span className="text-xs text-slate-500">History</span>}</div>{!selectedBranch ? <p className="mt-3 text-sm font-medium text-slate-700">{item.branch_name}{!item.branch_is_active ? <span className="ml-2 text-xs font-normal text-slate-500">Inactive branch</span> : null}</p> : null}<dl className="mt-3 grid min-w-0 gap-3 text-sm sm:grid-cols-[minmax(0,1fr)_minmax(0,2fr)_minmax(0,1fr)]"><div><dt className="text-xs text-slate-500">Category</dt><dd className="mt-1 font-medium text-slate-700">{humanLabel(item.category)}</dd></div><div><dt className="text-xs text-slate-500">On Hand</dt><dd className="mt-1 whitespace-pre-line break-words font-semibold leading-6 tabular-nums text-slate-900"><InventoryOnHand item={onHandItem(item)} /></dd></div><div><dt className="text-xs text-slate-500">Minimum</dt><dd className="mt-1 break-words font-semibold tabular-nums text-slate-700">{thresholdPresentation(item)}</dd></div></dl><InventoryOnHandDetails item={onHandItem(item)} />{selectedBranch ? <div className="mt-3">{manage(item, `inventory-management-mobile-${item.inventory_item_id}`)}</div> : null}</div>{selectedBranch && selectedItemId === item.inventory_item_id && requestKeys[item.inventory_item_id] ? <ManagementPanel item={item} panelId={`inventory-management-mobile-${item.inventory_item_id}`} operation={operation} requestKeys={requestKeys[item.inventory_item_id]} onOperationChange={setOperation} onClose={() => setSelectedItemId(null)} onSuccess={complete} /> : null}</article></InventoryOnHandProvider>)}</div></details>)}</>}
      <PaginationControls page={currentBalancesPage} pageSize={CURRENT_BALANCES_PAGE_SIZE} total={filteredItems.length} label="Current balances" onChange={(nextPage) => { setSelectedItemId(null); setBalancesPage(nextPage) }} />
    </section>
    <section className={panel} aria-labelledby="ledger-heading"><h2 id="ledger-heading" className="text-xl font-bold text-[#17365d]">Movement History</h2>
      {transactions.items.length === 0 ? <div className="mt-3 rounded-lg bg-slate-50 px-4 py-4"><p className="text-sm font-medium text-slate-600">No inventory movements yet.</p></div> : <div className="mt-4 overflow-x-auto rounded-lg border border-slate-200"><table className="min-w-full text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500"><tr>
        {['When', 'Branch / item', 'Movement', 'Before → after', 'Actor / source', 'Related record', 'Reason'].map(h => <th key={h} scope="col" className="px-4 py-3 font-semibold">{h}</th>)}</tr></thead><tbody className="divide-y divide-slate-200">{transactions.items.map(t => <tr key={t.id} className="align-top">
          <td className="whitespace-nowrap px-4 py-3">{date(t.created_at)}</td><td className="px-4 py-3 font-medium text-slate-800">{t.branch_name}<span className="mt-0.5 block font-normal text-slate-500">{t.item_display_name} · {unit(t.base_unit)}</span></td>
          <td className="px-4 py-3 capitalize">{t.transaction_type.replaceAll('_', ' ')}<span className="mt-0.5 block font-semibold tabular-nums text-slate-800">{t.quantity_delta > 0 ? '+' : ''}{number(t.quantity_delta)}</span></td>
          <td className="whitespace-nowrap px-4 py-3 tabular-nums">{number(t.quantity_before)} → {number(t.quantity_after)}</td>
          <td className="px-4 py-3">{t.actor_source}{t.actor_display_name && <span className="mt-0.5 block text-slate-500">{t.actor_display_name}</span>}</td>
          <td className="px-4 py-3 text-xs text-slate-600">{t.order_id && <span className="block">Order: {t.order_id}</span>}{t.release_record_id !== null && <span className="block">Release: {t.release_record_id}</span>}{!t.order_id && t.release_record_id === null && '—'}</td>
          <td className="px-4 py-3 text-slate-700">{t.reason || '—'}</td></tr>)}</tbody></table></div>}
      {transactions.total_count > 0 ? <nav aria-label="Inventory movement pages" className="mt-4 flex flex-col gap-3 sm:flex-row sm:items-center"><span className="text-sm text-slate-600">Page {transactions.current_page} of {Math.max(1, transactions.total_pages)} · {transactions.total_count} movements</span><div className="flex gap-2 sm:ml-auto">
        {transactions.current_page > 1 && <Link className="rounded-lg border border-slate-300 px-3 py-2 text-sm font-semibold text-slate-600 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-teal-700" href={url(selectedBranch, transactions.current_page - 1)}>Previous page</Link>}
        {transactions.current_page < transactions.total_pages && <Link className="rounded-lg border border-slate-300 px-3 py-2 text-sm font-semibold text-slate-600 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-teal-700" href={url(selectedBranch, transactions.current_page + 1)}>Next page</Link>}</div></nav> : null}
    </section>
    <section className={panel} aria-labelledby="reconciliation-heading"><div><h2 id="reconciliation-heading" className="text-xl font-bold text-[#17365d]">Inventory Integrity</h2><p className="mt-1 text-sm text-slate-500">Checks that current stock matches recorded inventory movements.</p></div>
      {reconciliation.summary.discrepancy_count === 0 ? <div className="mt-4"><div className="flex items-center gap-2 text-emerald-800"><span aria-hidden="true" className="flex size-6 items-center justify-center rounded-full bg-emerald-100 ring-1 ring-inset ring-emerald-200"><svg viewBox="0 0 20 20" fill="currentColor" className="size-4"><path fillRule="evenodd" d="M16.704 4.153a.75.75 0 0 1 .143 1.051l-8 10.5a.75.75 0 0 1-1.127.075l-4.5-4.5a.75.75 0 0 1 1.06-1.06l3.894 3.893 7.48-9.816a.75.75 0 0 1 1.05-.143Z" clipRule="evenodd" /></svg></span><p className="font-bold">Inventory records are consistent</p></div><p className="mt-2 text-sm text-slate-600">All {reconciliation.summary.total_checked} inventory balances are consistent with recorded movement history.</p><dl className="mt-4 grid overflow-hidden rounded-lg border border-slate-200 min-[420px]:grid-cols-3 min-[420px]:divide-x min-[420px]:divide-slate-200">{[
        ['Checked', reconciliation.summary.total_checked], ['Consistent', reconciliation.summary.consistent_count], ['Issues', reconciliation.summary.discrepancy_count],
      ].map(([label, value]) => <div key={label} className="flex items-baseline justify-between gap-3 border-t border-slate-200 px-4 py-2.5 first:border-t-0 min-[420px]:block min-[420px]:border-t-0"><dt className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</dt><dd className="font-bold tabular-nums text-[#17365d] min-[420px]:mt-1">{value}</dd></div>)}</dl></div> : <><div className="mt-4 flex items-center gap-2 text-red-800"><span aria-hidden="true" className="flex size-6 items-center justify-center rounded-full bg-red-100 text-sm font-bold ring-1 ring-inset ring-red-200">!</span><p className="font-bold">Inventory issues detected</p></div><div className="mt-4 grid overflow-hidden rounded-lg border border-slate-200 sm:grid-cols-3 sm:divide-x sm:divide-slate-200">{[
        ['Checked', reconciliation.summary.total_checked], ['Consistent', reconciliation.summary.consistent_count], ['Issues', reconciliation.summary.discrepancy_count],
      ].map(([label, value]) => <div key={label} className="border-t border-slate-200 px-4 py-3 first:border-t-0 sm:border-t-0"><h3 className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</h3><p className={`mt-1 text-2xl font-extrabold tabular-nums ${label === 'Issues' ? 'text-red-800' : 'text-[#17365d]'}`}>{value}</p></div>)}</div>
        <div className="mt-4 overflow-x-auto rounded-lg border border-slate-200"><table className="min-w-full text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500"><tr><th scope="col" className="px-4 py-3 font-semibold">Branch / item</th><th scope="col" className="px-4 py-3 font-semibold">Balance</th><th scope="col" className="px-4 py-3 font-semibold">Ledger</th><th scope="col" className="px-4 py-3 font-semibold">Issues</th></tr></thead>
          <tbody className="divide-y divide-slate-200">{reconciliation.items.filter(r => r.status === 'discrepancy').map(r => <tr key={`${r.branch_id}:${r.inventory_item_id}`}><td className="px-4 py-3 font-medium text-slate-800">{r.branch_name} · {r.item_display_name}{!r.item_is_active && ' · inactive'}</td>
            <td className="px-4 py-3 tabular-nums">{number(r.quantity_on_hand)} {unit(r.base_unit)}</td><td className="px-4 py-3">{r.transaction_count} entries · {r.chain_break_count} chain breaks</td>
            <td className="px-4 py-3"><ul className="list-inside list-disc space-y-1">{r.issues.map(issue => <li key={issue}>{issueLabel[issue]}</li>)}</ul></td></tr>)}</tbody></table></div></>}
    </section>
  </div></main>
}
