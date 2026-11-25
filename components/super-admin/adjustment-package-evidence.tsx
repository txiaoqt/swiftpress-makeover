'use client'

import { useEffect, useState } from 'react'
import type { InventoryBalance } from '../../lib/super-admin/inventory-administration'
import { suggestPackagesAfterDecrease } from '../../lib/inventory/package-adjustment-suggestion'

type Group = { id: number; kind: 'unopened' | 'opened'; count: string; capacity: string; remaining: string }
const field = 'mt-1 min-h-10 w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const numeric = (value: string) => /^\d+(?:\.\d{1,4})?$/.test(value) ? Number(value) : NaN

export function AdjustmentPackageEvidence({ item, direction, quantity, adjustmentUnit, onValidityChange }: {
  item: InventoryBalance
  direction: string
  quantity: string
  adjustmentUnit: string
  onValidityChange: (valid: boolean) => void
}) {
  const packageUnit = item.reporting_unit ?? item.base_unit
  const [groups, setGroups] = useState<Group[]>([{ id: 1, kind: 'unopened', count: '', capacity: String(item.units_per_reporting_unit), remaining: '' }])
  const [nextId, setNextId] = useState(2)
  const [confirmed, setConfirmed] = useState(false)
  const [notes, setNotes] = useState('')
  const suggested = direction === 'decrease' ? suggestPackagesAfterDecrease(item, quantity, adjustmentUnit) : null
  const useSuggestion = () => {
    if (suggested === null) return
    setGroups(suggested.map((group, index) => ({ ...group, id: index + 1 })))
    setNextId(suggested.length + 1)
    setConfirmed(false)
  }
  const amount = numeric(quantity)
  const unitFactor = adjustmentUnit === item.base_unit ? 1 : Number(item.units_per_reporting_unit)
  const expected = item.quantity_on_hand + (direction === 'decrease' ? -1 : 1) * amount * unitFactor
  const parsedGroups = groups.map(group => {
    const capacity = group.capacity.trim() === '' ? null : numeric(group.capacity)
    const remaining = group.kind === 'unopened' ? capacity : numeric(group.remaining)
    const count = group.kind === 'unopened' ? Number(group.count) : 1
    const groupValid = Number.isSafeInteger(count) && count > 0 &&
      (capacity === null || (Number.isFinite(capacity) && capacity > 0)) &&
      remaining !== null && Number.isFinite(remaining) && remaining > 0 &&
      (capacity === null || remaining <= capacity) &&
      (group.kind !== 'unopened' || capacity !== null) &&
      ((item.base_unit !== 'sheet' && item.base_unit !== 'piece') ||
        (Number.isInteger(remaining) && (capacity === null || Number.isInteger(capacity))))
    return {
      package: { unit: packageUnit, capacity, count, remaining, unopened: group.kind === 'unopened' },
      groupValid,
    }
  })
  const packages = parsedGroups.map(group => group.package)
  const total = packages.reduce((sum, group) => sum + group.count * (group.remaining ?? 0), 0)
  const validGroups = Number.isFinite(expected) && expected >= 0 && expected <= 9999999999.9999 &&
    groups.length <= 100 && parsedGroups.every(group => group.groupValid) &&
    Number.isFinite(total) && Math.abs(total - expected) <= 0.00001
  const valid = validGroups && confirmed && notes.trim().length >= 10 && notes.trim().length <= 1800
  useEffect(() => { onValidityChange(valid) }, [valid, onValidityChange])
  const change = (id: number, fields: Partial<Group>) => {
    setGroups(previous => previous.map(group => group.id === id ? { ...group, ...fields } : group))
  }
  const add = (kind: Group['kind']) => {
    if (groups.length >= 100) return
    setGroups(previous => [...previous, { id: nextId, kind, count: '', capacity: String(item.units_per_reporting_unit), remaining: '' }])
    setNextId(current => current + 1)
  }

  return <fieldset className="space-y-3 rounded-md border border-slate-200 p-3">
    <legend className="px-1 text-sm font-bold text-[#17365d]">Physical packages after adjustment</legend>
    <p className="text-xs leading-5 text-slate-600">Enter the actual unopened and opened packages that will remain after this correction. Package counts must equal the adjusted stock. Do not estimate or assume unopened packages.</p>
    {direction === 'decrease' && <div className="space-y-1">
      <button type="button" disabled={suggested === null} onClick={useSuggestion}
        className="min-h-9 rounded-md border border-slate-300 bg-white px-3 py-2 text-xs font-semibold text-teal-800 hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-50">
        Suggest remaining packages from verified records
      </button>
      <p className="text-xs text-slate-600">Suggestions are a draft based on previously verified package records, not proof of actual physical contents. Check every package and explicitly confirm the real physical count. Unverified or ambiguous package records cannot generate suggestions.</p>
    </div>}
    <p className="text-sm font-semibold text-slate-800">Expected adjusted balance: {Number.isFinite(expected) ? expected : 'Enter quantity'} {item.base_unit.replaceAll('_',' ')}</p>
    <input type="hidden" name="expected_balance" value={String(item.quantity_on_hand)} />
    <input type="hidden" name="expected_version" value={item.logical_packages?.version ?? ''} />
    <input type="hidden" name="package_groups" value={JSON.stringify(packages)} />
    <input type="hidden" name="package_evidence" value={notes.trim()} />
    {groups.map((group, index) => <fieldset key={group.id} className="rounded-md border border-slate-200 p-3">
      <legend className="px-1 text-xs font-semibold">Group {index + 1} — {group.kind === 'unopened' ? 'Unopened' : 'Opened'} {packageUnit.replaceAll('_',' ')}</legend>
      <div className="grid grid-cols-2 gap-2">
        <label className="text-xs font-semibold">Package condition
          <select className={`order-select ${field}`} value={group.kind} onChange={event => change(group.id, { kind: event.target.value as Group['kind'] })}>
            <option value="unopened">Unopened</option><option value="opened">Opened</option>
          </select>
        </label>
        <label className="text-xs font-semibold">Original capacity ({item.base_unit})
          <input className={field} type="number" min="0.0001" step="0.0001" value={group.capacity}
            onChange={event => change(group.id,{ capacity: event.target.value })} placeholder="Actual package size" />
        </label>
        {group.kind === 'unopened' ? <label className="text-xs font-semibold">Number of unopened packages
          <input className={field} type="number" min="1" max="9999999999" step="1" value={group.count}
            onChange={event => change(group.id,{ count:event.target.value })} placeholder="Count" />
        </label> : <label className="text-xs font-semibold">Contents remaining ({item.base_unit})
          <input className={field} type="number" min="0.0001" step="0.0001" value={group.remaining}
            onChange={event => change(group.id,{ remaining:event.target.value })} placeholder="Actual remaining" />
        </label>}
        <button type="button" disabled={groups.length === 1} onClick={() => setGroups(old => old.filter(row => row.id !== group.id))}
          className="self-end justify-self-end rounded-md px-3 py-2 text-xs font-semibold text-slate-600 hover:bg-slate-100 disabled:opacity-40">Remove group</button>
      </div>
    </fieldset>)}
    <div className="flex flex-wrap gap-2">
      <button type="button" disabled={groups.length >= 100} onClick={() => add('unopened')}
        className="rounded-md border border-slate-300 px-3 py-2 text-xs font-semibold disabled:opacity-50">+ Unopened group</button>
      <button type="button" disabled={groups.length >= 100} onClick={() => add('opened')}
        className="rounded-md border border-slate-300 px-3 py-2 text-xs font-semibold disabled:opacity-50">+ Opened package</button>
    </div>
    <label className="block text-xs font-semibold">What packages were physically counted or affected?
      <textarea className={field} rows={2} value={notes} maxLength={1800}
        onChange={event => setNotes(event.target.value)} placeholder="Describe the actual packages and adjustment evidence" />
    </label>
    <label className="flex items-start gap-2 text-xs text-slate-700">
      <input type="checkbox" className="mt-0.5 size-4 accent-teal-700" checked={confirmed} onChange={event => setConfirmed(event.target.checked)} name="physically_verified" value="yes"/>
      I confirmed the actual package counts and remaining contents after the adjustment.
    </label>
    {!valid && <p className="text-xs text-amber-800">Enter confirmed physical evidence whose total exactly matches the adjusted balance.</p>}
  </fieldset>
}
