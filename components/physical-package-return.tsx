'use client'

import { useActionState, useState } from 'react'

import {
  loadPhysicalPackageReturn, settlePhysicalPackageReturn,
  type ReturnPackageContext,
} from '../app/super-admin/inventory/transfers/package-return-actions'
import type { TransferActionState } from '../lib/inventory/transfer-actions'

const button = 'min-h-10 rounded-md border border-slate-300 bg-white px-3 py-2 text-sm font-semibold text-teal-800 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 disabled:opacity-50'
const field = 'mt-1 min-h-10 w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const decimal = /^(?:0|[1-9]\d{0,9})(?:\.\d{1,4})?$/
const positive = /^(?:[1-9]\d{0,9})(?:\.\d{1,4})?$/
const count = /^[1-9]\d{0,9}$/

type Group = { id: number; unopened: boolean; capacity: string; remaining: string; count: string }

function units4(value: string): bigint {
  if (!decimal.test(value)) throw Error('Invalid physical base units.')
  const [whole, fraction = ''] = value.split('.')
  return BigInt(whole) * BigInt(10000) + BigInt(fraction.padEnd(4, '0'))
}

export function PhysicalPackageReturn({ transferId, operationKey }: {
  transferId: string; operationKey: string
}) {
  const [expanded, setExpanded] = useState(false)
  const [loading, setLoading] = useState(false)
  const [context, setContext] = useState<ReturnPackageContext | null>(null)
  const [loadError, setLoadError] = useState('')
  const [returnQuantity, setReturnQuantity] = useState('')
  const [rows, setRows] = useState<Group[]>([])
  const [nextId, setNextId] = useState(1)
  const [reason, setReason] = useState('')
  const [reference, setReference] = useState('')
  const [evidence, setEvidence] = useState('')
  const [confirmed, setConfirmed] = useState(false)
  const [reconciliationId] = useState(() => crypto.randomUUID())
  const [state, submit, pending] = useActionState(settlePhysicalPackageReturn,
    { status: 'idle', message: '', key: operationKey } as TransferActionState)

  const load = async () => {
    setExpanded(true)
    setLoading(true)
    setLoadError('')
    setContext(null)
    setRows([])
    setReturnQuantity('')
    setConfirmed(false)
    try { setContext(await loadPhysicalPackageReturn(transferId)) }
    catch { setLoadError('The protected return context could not be loaded. No stock was changed.') }
    finally { setLoading(false) }
  }
  const addGroup = () => {
    if (rows.length >= 100) return
    setRows(old => [...old, { id: nextId, unopened: true,
      capacity: context?.state === 'available' ? String(context.capacity) : '',
      remaining: '', count: '1' }])
    setNextId(old => old + 1)
    setConfirmed(false)
  }
  const change = (id: number, value: Partial<Group>) => {
    setRows(old => old.map(group => group.id === id ? { ...group, ...value } : group))
    setConfirmed(false)
  }
  const available = context?.state === 'available' ? context : null
  const validQuantity = !!available && positive.test(returnQuantity) &&
    (available.baseUnit === 'meter' || available.baseUnit === 'milliliter' ||
      !returnQuantity.includes('.')) &&
    Number(returnQuantity) <= available.inTransit
  const validGroups = rows.length > 0 && rows.length <= 100 && rows.every(group =>
    positive.test(group.capacity) && positive.test(group.remaining) &&
    Number(group.remaining) <= Number(group.capacity) &&
    count.test(group.count) && (group.unopened
      ? Number(group.remaining) === Number(group.capacity)
      : group.count === '1'))
  let balancesMatch = false
  if (available && validQuantity && validGroups) {
    try {
      const total = rows.reduce((sum, group) =>
        sum + units4(group.remaining) * BigInt(group.count), BigInt(0))
      // This is exact 4-decimal base-unit reconciliation, never a
      // guessed floor/remainder of paper packages.
      balancesMatch = total === units4(String(available.stockBalance)) +
        units4(returnQuantity)
    } catch { balancesMatch = false }
  }
  const canSubmit = !!available && !pending && state.status !== 'success' &&
    balancesMatch && reason.trim().length >= 10 && reason.trim().length <= 200 &&
    reference.trim().length >= 3 && reference.trim().length <= 200 &&
    evidence.trim().length >= 10 && evidence.trim().length <= 2000 && confirmed
  const packages = rows.map(row => ({
    unit: available?.packageUnit ?? '', capacity: Number(row.capacity),
    count: Number(row.count), remaining: Number(row.remaining), unopened: row.unopened,
  }))

  return <section className="mt-3 rounded-md border border-teal-200 bg-teal-50 p-3">
    <button type="button" className={button} aria-expanded={expanded}
      onClick={() => expanded ? setExpanded(false) : void load()}>
      {expanded ? 'Hide package return' : 'Return in-transit physical packages'}
    </button>
    {expanded && <>
      {loading && <p role="status" className="mt-2 text-sm">Loading protected return details…</p>}
      {loadError && <p role="alert" className="mt-2 text-sm text-red-800">{loadError}</p>}
      {context?.state === 'unavailable' && <p className="mt-2 text-sm text-amber-900">
        Protected return tracking is unavailable until the reviewed migration is installed.</p>}
      {context?.state === 'ineligible' && <p className="mt-2 text-sm text-slate-700">
        No eligible in-transit physically packaged stock is available for this return.</p>}
      {available && <form action={submit} className="mt-3 space-y-3">
        <p className="text-sm text-slate-800">Current source stock: {available.stockBalance} {available.baseUnit};
          in transit: {available.inTransit} {available.baseUnit}.
          Source packages are {available.verified ? 'Verified' : 'Unverified'}.
          Record a new complete physical count of <strong>all source stock after this return</strong>;
          do not assume that returned units form unopened packages.</p>
        <input type="hidden" name="transfer_id" value={transferId}/>
        <input type="hidden" name="operation_id" value={state.key}/>
        <input type="hidden" name="reconciliation_id" value={reconciliationId}/>
        <input type="hidden" name="expected_balance" value={available.stockBalance}/>
        <input type="hidden" name="expected_version" value={available.version}/>
        <input type="hidden" name="package_groups" value={JSON.stringify(packages)}/>
        <label className="block text-sm font-semibold">Actual quantity returned ({available.baseUnit})
          <input type="number" className={field} name="quantity_base" min="0.0001"
            max={available.inTransit} step={available.baseUnit === 'meter' || available.baseUnit === 'milliliter' ? '0.0001' : '1'}
            required value={returnQuantity} onChange={event => { setReturnQuantity(event.target.value); setConfirmed(false) }}/>
        </label>
        {rows.map((group, index) => <fieldset key={group.id}
          className="rounded-md border border-teal-200 bg-white p-3">
          <legend className="text-sm font-semibold">Physically counted package group {index + 1}</legend>
          <label className="block text-xs font-semibold">Condition
            <select className={`order-select ${field}`} value={group.unopened ? 'unopened' : 'opened'}
              onChange={event => change(group.id, { unopened: event.target.value === 'unopened',
                count: '1', remaining: '' })}>
              <option value="unopened">Unopened</option><option value="opened">Opened</option>
            </select></label>
          <label className="block text-xs font-semibold">Original package capacity ({available.baseUnit})
            <input className={field} type="number" min="0.0001" step="0.0001"
              value={group.capacity} required
              onChange={event => change(group.id, { capacity: event.target.value, remaining: '' })}/>
          </label>
          <label className="block text-xs font-semibold">Actual remaining per package ({available.baseUnit})
            <input className={field} type="number" min="0.0001" step="0.0001"
              value={group.remaining} required
              onChange={event => change(group.id, { remaining: event.target.value })}/>
          </label>
          {group.unopened && <label className="block text-xs font-semibold">Unopened package count
            <input className={field} type="number" min="1" step="1" required value={group.count}
              onChange={event => change(group.id, { count: event.target.value })}/>
          </label>}
          <button className={button} type="button" onClick={() => {
            setRows(old => old.filter(row => row.id !== group.id));setConfirmed(false)
          }}>Remove counted group</button>
        </fieldset>)}
        <button className={button} type="button" onClick={addGroup}
          disabled={rows.length >= 100}>Add physically counted package group</button>
        {validQuantity && <p className={balancesMatch ? 'text-sm text-teal-900' : 'text-sm text-amber-900'}>
          {balancesMatch
            ? 'Package count equals current source stock plus actual returned units.'
            : 'Package contents must exactly equal current source stock plus returned units.'}</p>}
        <label className="block text-sm font-semibold">Return reason (10–200 characters)
          <textarea className={field} name="reason" minLength={10} maxLength={200} rows={2} required
            value={reason} onChange={event => { setReason(event.target.value);setConfirmed(false) }}/>
        </label>
        <label className="block text-sm font-semibold">Physical evidence reference (3–200 characters)
          <input className={field} name="evidence_reference" minLength={3} maxLength={200} required
            value={reference} onChange={event => { setReference(event.target.value);setConfirmed(false) }}/>
        </label>
        <label className="block text-sm font-semibold">Full physical count evidence (10–2000 characters)
          <textarea className={field} name="evidence" minLength={10} maxLength={2000} rows={3} required
            value={evidence} onChange={event => { setEvidence(event.target.value);setConfirmed(false) }}/>
        </label>
        <label className="flex items-start gap-2 text-sm text-slate-800">
          <input className="mt-1" type="checkbox" name="physical_confirmation" value="yes"
            checked={confirmed} onChange={event => setConfirmed(event.target.checked)}/>
          I physically counted the complete source stock after the return and confirm these exact packages.</label>
        <button className={button} type="submit" disabled={!canSubmit}>
          {pending ? 'Recording physical return…' : 'Settle return with verified package count'}</button>
        {state.status !== 'idle' && <p role={state.status === 'error' ? 'alert' : 'status'}
          className={state.status === 'error' ? 'text-sm text-red-800' : 'text-sm text-teal-900'}>
          {state.message}</p>}
      </form>}
    </>}
  </section>
}
