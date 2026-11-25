'use client'

import { useActionState, useState } from 'react'
import {
  approveWithPhysicalPackages, confirmPhysicalPackages,
  reportPhysicalPackageDiscrepancy, loadSourcePhysicalPackages, loadPhysicalReceipt,
} from '../app/staff/inventory/transfers/package-actions'
import type { TransferActionState } from '../lib/inventory/transfer-actions'
import type { PackageChoices, PackageReceipt } from '../lib/inventory/package-transfer-read'

const button = 'min-h-10 rounded-md border border-slate-300 bg-white px-3 py-2 text-sm font-semibold text-teal-800 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 disabled:opacity-50'
const field = 'mt-1 min-h-10 w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const whole = /^(?:0|[1-9]\d{0,9})$/
const precise = /^(?:0|[1-9]\d{0,9})(?:\.\d{1,4})?$/

function Feedback({ state }: { state: TransferActionState }) {
  if (state.status === 'idle') return null
  return <p role={state.status === 'error' ? 'alert' : 'status'}
    className={state.status === 'error' ? 'text-sm font-semibold text-red-800' : 'text-sm font-semibold text-teal-800'}>
    {state.message}
  </p>
}

export function PhysicalPackageDispatch({
  transferId, requestedBase, quantity, unit, operationKey,
}: {
  transferId: string; requestedBase: number; quantity: number; unit: string; operationKey: string
}) {
  const [opened, setOpened] = useState(false)
  const [loading, setLoading] = useState(false)
  const [choices, setChoices] = useState<PackageChoices | null>(null)
  const [failure, setFailure] = useState('')
  const [entries, setEntries] = useState<Record<string, { unopened: string; opened_base: string }>>({})
  const [confirmed, setConfirmed] = useState(false)
  const [reason, setReason] = useState('')
  const [state, submit, pending] = useActionState(approveWithPhysicalPackages,
    { status: 'idle', message: '', key: operationKey } as TransferActionState)

  const load = async () => {
    setOpened(true)
    setLoading(true)
    setFailure('')
    setConfirmed(false)
    setChoices(null)
    setEntries({})
    try { setChoices(await loadSourcePhysicalPackages(transferId)) }
    catch { setFailure('Physical package details could not be read. No stock was changed.') }
    finally { setLoading(false) }
  }

  const selection = choices?.state === 'available'
    ? choices.batches.flatMap(batch => {
      const data = entries[batch.batch_id] ?? { unopened: '0', opened_base: '0' }
      return whole.test(data.unopened) && precise.test(data.opened_base) &&
        (data.unopened !== '0' || Number(data.opened_base) !== 0)
        ? [{ batch_id: batch.batch_id, unopened: data.unopened, opened_base: data.opened_base }]
        : []
    }) : []
  const validEntries = choices?.state === 'available' && selection.length > 0 &&
    choices.batches.every(batch => {
      const data = entries[batch.batch_id] ?? { unopened: '0', opened_base: '0' }
      return whole.test(data.unopened) && precise.test(data.opened_base) &&
        Number(data.unopened) <= Number(batch.unopened) &&
        Number(data.opened_base) <= Number(batch.opened_base)
    })
  const sourceForm = choices?.state === 'available' && validEntries && confirmed && state.status !== 'success'

  return <div className="space-y-3 rounded-lg border border-teal-200 bg-teal-50/40 p-3">
    <button className={button} type="button" onClick={() => opened ? setOpened(false) : void load()}
      aria-expanded={opened}>
      {opened ? 'Hide physical package dispatch' : 'Approve with verified physical packages'}
    </button>
    {opened && <>
      {loading && <p role="status" className="text-sm">Checking source package verification…</p>}
      {failure && <p role="alert" className="text-sm font-semibold text-red-800">{failure}</p>}
      {choices?.state === 'unavailable' && <p role="status" className="text-sm text-amber-900">
        Protected package transfers are not available until the approved database migration is installed.
      </p>}
      {choices?.state === 'ineligible' && <p className="text-sm text-amber-900">
        This source has no trusted physical package breakdown. A real physical count is required before
        this transfer can retain Verified package status.
      </p>}
      {choices?.state === 'available' && <form action={submit} className="space-y-3">
        <p className="text-sm text-slate-700">Requested transfer: <strong>{quantity} {unit}</strong>
          {' '}({requestedBase} base units). Identify exactly which real packages will leave the source.
          No packages are preselected.</p>
        <input type="hidden" name="operation_id" value={state.key} />
        <input type="hidden" name="transfer_id" value={transferId} />
        <input type="hidden" name="quantity" value={quantity} />
        <input type="hidden" name="physical_selection" value={JSON.stringify(selection)} />
        <input type="hidden" name="source_version" value={choices.version} />
        {choices.batches.map(batch => {
          const current = entries[batch.batch_id] ?? { unopened: '0', opened_base: '0' }
          return <fieldset key={batch.batch_id} className="space-y-2 rounded-md border border-slate-200 bg-white p-3">
            <legend className="px-1 text-xs font-bold text-slate-700">Physical batch {batch.batch_id}</legend>
            <p className="text-xs text-slate-600">Original capacity: {batch.capacity} base units per {batch.unit};
              Available unopened: {batch.unopened}; Available opened contents: {batch.opened_base}</p>
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <label className="text-xs font-semibold">Actual unopened packages dispatched
                <input className={field} type="number" min="0" max={batch.unopened} step="1"
                  value={current.unopened} onChange={event => {
                    setConfirmed(false)
                    setEntries(previous => ({ ...previous, [batch.batch_id]: { ...current, unopened: event.target.value } }))
                  }} />
              </label>
              <label className="text-xs font-semibold">Actual opened contents dispatched (base units)
                <input className={field} type="number" min="0" max={batch.opened_base} step="0.0001"
                  value={current.opened_base} onChange={event => {
                    setConfirmed(false)
                    setEntries(previous => ({ ...previous, [batch.batch_id]: { ...current, opened_base: event.target.value } }))
                  }} />
              </label>
            </div>
          </fieldset>
        })}
        <label className="block text-xs font-semibold">Reason (optional)
          <textarea className={field} name="reason" maxLength={200} value={reason}
            onChange={event => setReason(event.target.value)} rows={2} />
        </label>
        <label className="flex items-start gap-2 text-sm text-slate-700">
          <input type="checkbox" className="mt-1 accent-teal-700" checked={confirmed}
            onChange={event => setConfirmed(event.target.checked)} />
          I physically identified these exact unopened and opened packages for dispatch.
        </label>
        <button type="submit" disabled={pending || !sourceForm} className={button}>
          {pending ? 'Recording dispatch…' : 'Approve and record exact package manifest'}
        </button>
        <Feedback state={state} />
      </form>}
    </>}
  </div>
}

export function PhysicalPackageReceipt({ transferId, operationKey, discrepancyOperationKey }: {
  transferId: string; operationKey: string; discrepancyOperationKey: string
}) {
  const [opened, setOpened] = useState(false)
  const [loading, setLoading] = useState(false)
  const [receipt, setReceipt] = useState<PackageReceipt | null>(null)
  const [failure, setFailure] = useState('')
  const [confirmed, setConfirmed] = useState(false)
  const [state, submit, pending] = useActionState(confirmPhysicalPackages,
    { status: 'idle', message: '', key: operationKey } as TransferActionState)
  const load = async () => {
    setOpened(true); setLoading(true); setReceipt(null); setFailure(''); setConfirmed(false)
    try { setReceipt(await loadPhysicalReceipt(transferId)) }
    catch { setFailure('Protected receipt could not be read. Stock has not been changed.') }
    finally { setLoading(false) }
  }
  return <section className="mt-3 rounded-lg border border-slate-200 bg-slate-50 p-3">
    <button className={button} type="button" onClick={() => opened ? setOpened(false) : void load()}
      aria-expanded={opened}>
      {opened ? 'Hide physical receipt' : 'Check received physical packages'}
    </button>
    {opened && <>
      {loading && <p role="status" className="mt-2 text-sm">Loading protected transfer manifest…</p>}
      {failure && <p role="alert" className="mt-2 text-sm text-red-800">{failure}</p>}
      {receipt?.state === 'unavailable' && <p className="mt-2 text-sm text-amber-900">
        Package confirmation is unavailable until its database contract is installed.
      </p>}
      {receipt?.state === 'none' && <p className="mt-2 text-sm text-slate-600">
        No physical-package manifest was recorded for this legacy transfer. Its stock is not
        automatically Verified. Use a real package count to establish package evidence.
      </p>}
      {receipt?.state === 'record' && receipt.status !== 'awaiting_receipt' &&
        <p className="mt-2 text-sm text-slate-700">
          Physical receipt outcome: <strong>{receipt.status.replaceAll('_',' ')}</strong>.
        </p>}
      {receipt?.state === 'record' && receipt.status === 'awaiting_receipt' && <form action={submit}
        className="mt-3 space-y-3">
        <p className="text-sm text-slate-700">Inspect the real packages received against this
          immutable source manifest. Recorded quantities were already transferred; this
          confirmation does not add stock a second time.</p>
        <input type="hidden" name="transfer_id" value={transferId} />
        <input type="hidden" name="operation_id" value={state.key} />
        <input type="hidden" name="expected_version" value={receipt.expected_version} />
        {receipt.packages.map((group, index) =>
          <p key={index} className="rounded-md border border-slate-200 bg-white p-3 text-sm text-slate-700">
            {group.unopened ? group.count + ' unopened' : 'Opened'} {group.unit}
            {' '}— original capacity {group.capacity}, actual remaining contents {group.remaining}
          </p>)}
        <label className="flex items-start gap-2 text-sm text-slate-700">
          <input name="physical_confirmation" type="checkbox" value="yes" checked={confirmed}
            onChange={event => setConfirmed(event.target.checked)} className="mt-1 accent-teal-700" />
          I physically checked that all received packages and their contents match this manifest.
        </label>
        <button type="submit" className={button} disabled={!confirmed || pending || state.status === 'success'}>
          {pending ? 'Confirming physical receipt…' : 'Confirm physical receipt'}
        </button>
        <Feedback state={state} />
        <p className="text-xs text-slate-600">If the physical receipt differs, do not confirm.
          Report the discrepancy for a protected manual resolution. Previously Unverified stock
          cannot be certified by this receipt alone.</p>
      </form>}
      {receipt?.state === 'record' && receipt.status === 'awaiting_receipt' &&
        <PhysicalPackageDiscrepancy key={receipt.expected_version} transferId={transferId}
          receipt={receipt} operationKey={discrepancyOperationKey} />}
    </>}
  </section>
}

type ObservedGroup = {
  id: number; unit: string; capacity: string; remaining: string; count: string; unopened: boolean
}

function PhysicalPackageDiscrepancy({ transferId, receipt, operationKey }: {
  transferId: string; receipt: Extract<PackageReceipt, { state: 'record' }>; operationKey: string
}) {
  const [groups, setGroups] = useState<ObservedGroup[]>(() =>
    receipt.packages.map((g, i) => ({ ...g, id: i + 1 })))
  const [nextId, setNextId] = useState(receipt.packages.length + 1)
  const [reason, setReason] = useState('')
  const [confirmed, setConfirmed] = useState(false)
  const [state, submit, pending] = useActionState(reportPhysicalPackageDiscrepancy,
    { status: 'idle', message: '', key: operationKey } as TransferActionState)
  const change = (id: number, patch: Partial<ObservedGroup>) => {
    setConfirmed(false)
    setGroups(rows => rows.map(r => r.id === id ? { ...r, ...patch } : r))
  }
  const add = () => {
    if (groups.length >= 100) return
    const capacity = receipt.packages[0]?.capacity ?? '1'
    const unit = receipt.packages[0]?.unit ?? ''
    setGroups(rows => [...rows, { id: nextId, capacity, remaining: capacity,
      count: '1', unopened: true, unit }])
    setNextId(id => id + 1)
    setConfirmed(false)
  }
  const physical = groups.filter(r => Number(r.count) > 0 && Number(r.remaining) > 0)
    .map(r => ({ capacity: r.capacity, count: r.count, remaining: r.remaining,
      unopened: r.unopened, unit: r.unit }))
  const observedValid = groups.every(r =>
    whole.test(r.count) && precise.test(r.capacity) && Number(r.capacity) > 0 &&
    precise.test(r.remaining) && Number(r.remaining) <= Number(r.capacity) &&
    (!r.unopened ? r.count === '1' || r.remaining === '0' : r.remaining === r.capacity))
  const canSubmit = !pending && state.status !== 'success' &&
    observedValid && reason.trim().length >= 10 && reason.trim().length <= 200 && confirmed
  return <details className="mt-3 rounded-md border border-amber-300 bg-amber-50 p-3">
    <summary className="order-disclosure cursor-pointer font-semibold text-amber-950">Report physical receipt discrepancy</summary>
    <form action={submit} className="mt-3 space-y-3">
      <p className="text-sm text-amber-950">Enter what was actually received, not what the manifest claims.
        This report does not change stock or verify packages. It creates an auditable exception for resolution.</p>
      <input type="hidden" name="transfer_id" value={transferId}/>
      <input type="hidden" name="operation_id" value={state.key}/>
      <input type="hidden" name="expected_version" value={receipt.expected_version}/>
      <input type="hidden" name="observed_packages" value={JSON.stringify(physical)}/>
      {groups.map((group, index) => <fieldset key={group.id} className="space-y-2 rounded-md border border-amber-200 bg-white p-3">
        <legend className="text-sm font-semibold">Observed group {index + 1}</legend>
        <label className="block text-xs font-semibold">Package condition
          <select className={`order-select ${field}`} value={group.unopened ? 'sealed' : 'opened'}
            onChange={e => change(group.id, { unopened: e.target.value === 'sealed',
              count: e.target.value === 'sealed' ? '1' : '1',
              remaining: e.target.value === 'sealed' ? group.capacity : group.remaining })}>
            <option value="sealed">Unopened</option><option value="opened">Opened</option>
          </select>
        </label>
        <label className="block text-xs font-semibold">Original capacity ({group.unit})
          <input className={field} type="number" min="0.0001" step="0.0001"
            value={group.capacity}
            onChange={e => change(group.id, { capacity: e.target.value,
              ...(group.unopened ? { remaining: e.target.value } : {}) })}/>
        </label>
        {group.unopened ? <label className="block text-xs font-semibold">Actual unopened package count (0 if missing)
          <input className={field} type="number" min="0" step="1" value={group.count}
            onChange={e => change(group.id, { count: e.target.value })}/>
        </label> : <label className="block text-xs font-semibold">Actual remaining contents (0 if missing)
          <input className={field} type="number" min="0" step="0.0001" value={group.remaining}
            onChange={e => change(group.id, { remaining: e.target.value })}/>
        </label>}
        <button className={button} type="button" onClick={() => {
          setConfirmed(false)
          setGroups(rows => rows.filter(r => r.id !== group.id))
        }}>Remove group</button>
      </fieldset>)}
      <button className={button} type="button" disabled={groups.length >= 100} onClick={add}>
        Add actual package group</button>
      <label className="block text-xs font-semibold">Discrepancy evidence / reason (required, 10–200 characters)
        <textarea className={field} value={reason} onChange={e => { setReason(e.target.value); setConfirmed(false) }}
          name="reason" maxLength={200} rows={3} required/>
      </label>
      <label className="flex items-start gap-2 text-sm text-amber-950">
        <input type="checkbox" name="physical_confirmation" value="yes" checked={confirmed}
          onChange={e => setConfirmed(e.target.checked)} className="mt-1 accent-amber-800"/>
        I physically inspected these received packages and confirm the observed discrepancy.
      </label>
      <button className={button} type="submit" disabled={!canSubmit}>
        {pending ? 'Recording discrepancy…' : 'Record discrepancy without changing stock'}
      </button>
      <Feedback state={state}/>
    </form>
  </details>
}
