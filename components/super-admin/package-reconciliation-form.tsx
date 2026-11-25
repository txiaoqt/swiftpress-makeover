'use client'

import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'
import { reconcileInventoryPackagesAction, type PackageReconciliationState } from '../../app/super-admin/inventory/package-action'
import type { InventoryBalance } from '../../lib/super-admin/inventory-administration'
import { inventoryQuantity, inventoryUnit } from '../../lib/inventory/unit-presentation'
import { isPhotoPaper, photoObservedCount, type PhotoGroup, type PhotoCountGroup } from '../../lib/inventory/photo-paper'

const field = 'mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 font-normal focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
type Submission = Readonly<{ request: string; entries: ReadonlyArray<readonly [string, string]> }>
type Attempt = { submission: Submission; pending: boolean; result: PackageReconciliationState }
type Session = { request: string; attempt?: Attempt }
const AttemptsContext = createContext<{
  sessions: Record<string, Session>
  submit: (scope: string, request: string, form: FormData, onSuccess: (message: string) => void) => Promise<void>
  retry: (scope: string, onSuccess: (message: string) => void) => Promise<void>
  begin: (scope: string) => void
} | null>(null)

// This owner outlives both responsive forms, panel remounts, and inventory prop refreshes.
export function PackageReconciliationProvider({ children }: { children: ReactNode }) {
  const current = useRef<Record<string, Session>>({})
  const [sessions, setSessions] = useState<Record<string, Session>>({})
  const unresolved = Object.values(sessions).some(({ attempt }) => attempt && (attempt.pending || !attempt.result.outcome || attempt.result.outcome === 'unresolved'))
  useEffect(() => {
    if (!unresolved) return
    const warn = (event: BeforeUnloadEvent) => event.preventDefault()
    window.addEventListener('beforeunload', warn)
    return () => window.removeEventListener('beforeunload', warn)
  }, [unresolved])
  const save = (scope: string, session: Session) => {
    current.current = { ...current.current, [scope]: session }
    setSessions(current.current)
  }
  const run = async (scope: string, submission: Submission, onSuccess: (message: string) => void) => {
    const previous: PackageReconciliationState = { status: 'idle', message: '', idempotencyKey: submission.request }
    save(scope, { request: submission.request, attempt: { submission, pending: true, result: previous } })
    const payload = new FormData()
    for (const [name, value] of submission.entries) payload.append(name, value)
    let result: PackageReconciliationState
    try {
      result = await reconcileInventoryPackagesAction(previous, payload)
      if (!result || !['unresolved', 'rejected', 'recorded', 'verified'].includes(result.outcome ?? '')) throw new Error('Unconfirmed response')
    }
    catch { result = { status: 'error', message: 'The outcome could not be confirmed. Retry the saved request.', idempotencyKey: submission.request, outcome: 'unresolved' } }
    save(scope, { request: submission.request, attempt: { submission, pending: false, result } })
    if (result.outcome === 'verified' || result.outcome === 'recorded' && result.status === 'success') onSuccess(result.message)
  }
  const submit = async (scope: string, request: string, form: FormData, onSuccess: (message: string) => void) => {
    if (current.current[scope]?.attempt) return
    const entries = Array.from(form.entries(), ([name, value]) => {
      if (typeof value !== 'string') throw new Error('Invalid package evidence')
      return Object.freeze([name, value] as const)
    })
    // Capture actual successful form controls synchronously, before the first await.
    const submission: Submission = Object.freeze({ request, entries: Object.freeze(entries) })
    await run(scope, submission, onSuccess)
  }
  const retry = async (scope: string, onSuccess: (message: string) => void) => {
    const attempt = current.current[scope]?.attempt
    if (!attempt || attempt.pending || attempt.result.outcome === 'rejected' || attempt.result.outcome === 'verified') return
    await run(scope, attempt.submission, onSuccess)
  }
  const begin = (scope: string) => {
    const attempt = current.current[scope]?.attempt
    if (!attempt || attempt.pending || !attempt.result.outcome || attempt.result.outcome === 'unresolved') return
    save(scope, { request: crypto.randomUUID() })
  }
  return <AttemptsContext.Provider value={{ sessions, submit, retry, begin }}>
    {unresolved ? <p role="status" className="mx-4 mt-4 rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-950">A physical count is still unresolved. Keep this Inventory page open and retry the saved request. Leaving this page or reloading clears the saved submission.</p> : null}
    {children}
  </AttemptsContext.Provider>
}

export function PackageReconciliationForm({ item, requestKey, onSuccess }: {
  item: InventoryBalance; requestKey: string; onSuccess: (message: string) => void
}) {
  const owner = useContext(AttemptsContext)
  if (!owner) throw new Error('Package reconciliation owner is required')
  const scope = `${item.branch_id}:${item.inventory_item_id}`
  const session = owner.sessions[scope]
  const attempt = session?.attempt
  if (attempt) {
    const saved = new Map(attempt.submission.entries)
    const savedPhotoGroups = saved.has('photo_groups') ? JSON.parse(saved.get('photo_groups')!) as Array<PhotoGroup | PhotoCountGroup> : null
    const resolved = attempt.result.outcome === 'rejected' || attempt.result.outcome === 'recorded' || attempt.result.outcome === 'verified'
    return <section className="space-y-4" aria-busy={attempt.pending}>
      <h3 className="text-lg font-bold text-[#17365d]">Saved physical count</h3>
      <p className="text-sm text-slate-700">Original stock: {saved.get('expected_balance')} {inventoryUnit(item.base_unit, 2)}. {!savedPhotoGroups ? <>Package unit: {saved.get('configured_package_unit')}. </> : null} This saved count stays unchanged when inventory refreshes.</p>
      <p className="whitespace-pre-wrap break-words text-sm text-slate-700">Notes: {saved.get('notes') || saved.get('evidence') || 'None'}</p>
      {savedPhotoGroups ? <ul className="space-y-1 text-sm text-slate-700">{savedPhotoGroups.map((row, index) => <li key={index}>{row.unopened ? row.unit === 'pack' ? `${inventoryQuantity(row.count)} full packs (${inventoryQuantity(row.capacity)} sheets each)` : `${inventoryQuantity(row.count)} whole sheets` : `${inventoryQuantity(row.whole)} whole sheets; ${inventoryQuantity(row.partial_count)} partial sheets in use${row.unit === 'pack' ? ' in one pack' : ''}${'remaining' in row ? `; usable contents: ${inventoryQuantity(row.remaining)} A4 sheets` : ''}`}</li>)}</ul> : null}
      {!saved.has('photo_groups') ? Array.from({ length: Number(saved.get('group_count')) }, (_, index) => <p key={index} className="text-sm text-slate-700">Group {index + 1}: {saved.get(`group_${index}_kind`)}, {saved.get(`group_${index}_count`)} {saved.get(`group_${index}_unit`)}; original capacity {saved.get(`group_${index}_capacity`) || 'unknown'}; remaining {saved.get(`group_${index}_remaining`) || saved.get(`group_${index}_capacity`)}.</p>) : null}
      {attempt.pending ? <p role="status">Verifying the saved request…</p> : <>
        <StatusNotice tone={attempt.result.status === 'success' ? 'success' : 'error'}>{attempt.result.message}</StatusNotice>
        {!resolved ? <p className="text-sm text-slate-700">The original outcome is unresolved. Retry this saved request before starting another physical count.</p> : null}
        {attempt.result.outcome !== 'rejected' && attempt.result.outcome !== 'verified' && !(attempt.result.outcome === 'recorded' && attempt.result.status === 'success') ? <button type="button" className={field} onClick={() => { void owner.retry(scope, onSuccess) }}>Retry saved request</button> : null}
        {resolved ? <button type="button" className={field} onClick={() => owner.begin(scope)}>Start a separate physical count</button> : null}
      </>}
    </section>
  }
  const request = session?.request ?? requestKey
  if (isPhotoPaper(item.code)) return <PhotoCountEditor key={`${scope}:${request}`} item={item} requestKey={request} submit={form => owner.submit(scope, request, form, onSuccess)} />
  return <PackageCountEditor key={`${scope}:${request}`} item={item} requestKey={request} submit={form => owner.submit(scope, request, form, onSuccess)} />
}

type PhotoKind = 'whole' | 'partial' | 'full_pack' | 'opened_pack'
function PhotoCountEditor({ item, requestKey, submit }: { item: InventoryBalance; requestKey: string; submit: (form: FormData) => Promise<void> }) {
  const [groups, setGroups] = useState<Array<{ id: number; kind: PhotoKind }>>([{ id: 0, kind: 'whole' }])
  const [counted, setCounted] = useState<{ groups: PhotoCountGroup[]; whole: number; partial: number } | null>(null)
  const next = useRef(1)
  function read(form: FormData) {
    const rows: PhotoCountGroup[] = []
    const number = (index: number, name: string) => {
      const value = form.get(`photo_${index}_${name}`)
      if (typeof value !== 'string' || !/^\d{1,10}$/.test(value)) throw Error('Enter the actual count')
      return Number(value)
    }
    groups.forEach(({ kind }, index) => {
      const pack = kind === 'full_pack' || kind === 'opened_pack'
      const full = kind === 'full_pack' || kind === 'whole'
      const capacity = pack ? number(index, 'capacity') : 1
      const n = kind === 'opened_pack' ? 1 : number(index, 'count')
      const whole = full ? capacity : kind === 'opened_pack' ? number(index, 'whole') : 0
      const partial = full ? 0 : kind === 'partial' ? n : number(index, 'partial_count')
      if (n === 0 && full || !full && whole === 0 && partial === 0) return
      rows.push({ unit: pack ? 'pack' : 'sheet', capacity, count: n, unopened: full, whole, partial_count: partial })
    })
    return photoObservedCount(rows)
  }
  if (item.logical_photo_paper?.contract_version !== 1 || item.logical_photo_paper.count_contract_version !== 1 || item.base_unit !== 'sheet') return <p>Physical photo-paper counting is temporarily unavailable. Counts have not been saved.</p>
  return <form className="space-y-4" onInput={event => {
    if (Array.from(event.currentTarget.querySelectorAll<HTMLInputElement>('input[type="number"]')).some(input => !input.validity.valid)) { setCounted(null); return }
    try { setCounted(read(new FormData(event.currentTarget))) } catch { setCounted(null) }
  }} action={form => {
    try {
      const actual = read(form)
      form.set('photo_groups', JSON.stringify(actual.groups))
      form.set('group_count', String(actual.groups.length))
      return submit(form)
    } catch { setCounted(null) }
  }}>
    <h3 className="text-lg font-bold text-[#17365d]">Verify Photo Paper Stock</h3>
    <p className="text-sm font-semibold text-slate-700">Recorded stock: {inventoryQuantity(item.quantity_on_hand)} {inventoryUnit(item.base_unit, 2)} &middot; Base Unit: {inventoryUnit(item.base_unit)}</p>
    <p className="text-sm text-slate-600">Enter your actual physical count. Add partial sheets or packs only when present.</p>
    <input type="hidden" name="branch_id" value={item.branch_id}/><input type="hidden" name="inventory_item_id" value={item.inventory_item_id}/>
    <input type="hidden" name="idempotency_key" value={requestKey}/><input type="hidden" name="expected_balance" value={item.quantity_on_hand}/>
    <input type="hidden" name="photo_count_contract" value="1"/>
    <input type="hidden" name="expected_version" value={item.logical_photo_paper.version}/><input type="hidden" name="configured_package_unit" value="physical photo-paper evidence"/>
    {groups.map(({ id, kind }, index) => kind === 'whole' ? <label key={id} className="block text-sm font-semibold">Whole Sheets<input className={field} name={`photo_${index}_count`} type="number" min={0} max={9999999999} step={1} required/></label> : kind === 'partial' ? <div key={id} className="space-y-1">
      <label className="block text-sm font-semibold">Partial Sheets<input className={field} name={`photo_${index}_count`} type="number" min={0} max={9999999999} step={1} required/></label>
      <button type="button" className="min-h-10 text-sm font-semibold text-red-700" onClick={() => { setCounted(null); setGroups(rows => rows.filter(row => row.id !== id)) }}>Remove partial sheets</button>
    </div> : <fieldset key={id} className="min-w-0 space-y-3 rounded-lg border border-slate-200 p-3">
      <legend className="px-1 text-sm font-semibold">Packs</legend>
      {kind.endsWith('pack') ? <label className="block text-sm font-semibold">Packs<select className={`order-select ${field}`} value={kind} onChange={event => { setCounted(null); setGroups(rows => rows.map(row => row.id === id ? { ...row, kind: event.target.value as PhotoKind } : row)) }}>
        <option value="full_pack">Full packs</option><option value="opened_pack">One pack in use</option>
      </select></label> : null}
      {kind.endsWith('pack') ? <label className="block text-sm font-semibold">Original pack capacity (sheets)<input className={field} name={`photo_${index}_capacity`} type="number" min={1} max={9999999999} step={1} required/></label> : null}
      {kind !== 'opened_pack' ? <label className="block text-sm font-semibold">Full packs<input className={field} name={`photo_${index}_count`} type="number" min={0} max={9999999999} step={1} required/></label> : <>
        <label className="block text-sm font-semibold">Whole sheets in this pack<input className={field} name={`photo_${index}_whole`} type="number" min={0} max={9999999999} step={1} required/></label>
        <label className="block text-sm font-semibold">Partial sheets in this pack<input className={field} name={`photo_${index}_partial_count`} type="number" min={0} max={9999999999} step={1} required/></label>
      </>}
      <button type="button" className="min-h-10 text-sm font-semibold text-red-700" onClick={() => { setCounted(null); setGroups(rows => rows.filter(row => row.id !== id)) }}>Remove packs</button>
    </fieldset>)}
    <div className="flex flex-wrap gap-2">{([['whole', 'Add Whole Sheets'], ['partial', 'Add Partial Sheets'], ['full_pack', 'Add Packs']] as const).filter(([kind]) => kind === 'full_pack' || !groups.some(row => row.kind === kind)).map(([kind, label]) => <button key={kind} type="button" className="min-h-11 rounded-lg border border-slate-300 px-3 text-sm font-semibold" disabled={groups.length >= 100} onClick={() => { setCounted(null); const id = next.current++; setGroups(rows => [...rows, { id, kind }]) }}>{label}</button>)}</div>
    <output aria-live="polite" className="block text-sm font-semibold">{counted ? `Physical count: ${inventoryQuantity(counted.whole)} whole ${inventoryUnit('sheet', counted.whole)} + ${inventoryQuantity(counted.partial)} partial ${inventoryUnit('sheet', counted.partial)}` : 'Enter the actual physical count.'}</output>
    {item.logical_photo_paper.observation ? <p className="text-sm text-slate-600">Last saved physical count: {inventoryQuantity(item.logical_photo_paper.observation.whole_sheets)} whole sheets; {inventoryQuantity(item.logical_photo_paper.observation.partial_sheets)} partial sheets. Counted {new Date(item.logical_photo_paper.observation.recorded_at).toLocaleString('en-PH')}.</p> : null}
    <label className="block text-sm font-semibold">Notes (optional)<textarea className={field} name="notes" rows={2} maxLength={1800}/></label>
    <label className="flex items-start gap-3 text-sm"><input type="checkbox" name="physically_verified" value="yes" required className="mt-1 size-4 shrink-0 accent-teal-700"/>I physically counted these packs, whole sheets and partial sheets.</label>
    <button disabled={!counted} className="min-h-11 rounded-lg bg-teal-700 px-4 font-semibold text-white disabled:opacity-50">Save physical count</button>
  </form>
}

function PackageCountEditor({ item, requestKey, submit }: { item: InventoryBalance; requestKey: string; submit: (form: FormData) => Promise<void> }) {
  const [groups, setGroups] = useState<Array<{ id: number; kind: 'unopened' | 'opened' }>>([{ id: 0, kind: 'unopened' }])
  const [physicalTotal, setPhysicalTotal] = useState<bigint | null>(null)
  const nextId = useRef(1)
  const base = item.base_unit === 'milliliter' ? 'mL' : inventoryUnit(item.base_unit, 2)
  const configuredUnit = item.reporting_unit
  const packageName = inventoryUnit(configuredUnit ?? 'pack')
  const scale = (value: string) => /^\d{1,10}(\.\d{1,4})?$/.test(value) ? BigInt(value.split('.')[0]) * BigInt(10000) + BigInt((value.split('.')[1] ?? '').padEnd(4, '0')) : null
  const recorded = scale(String(item.quantity_on_hand))
  const physicalText = physicalTotal === null ? '' : `${physicalTotal / BigInt(10000)}${physicalTotal % BigInt(10000) ? '.' + (physicalTotal % BigInt(10000)).toString().padStart(4, '0').replace(/0+$/, '') : ''}`
  const supportedUnits = item.base_unit === 'milliliter' ? ['bottle', 'pack', 'cartridge'] : item.base_unit === 'sheet' ? ['ream'] : item.base_unit === 'piece' ? ['pack'] : []
  if (!item.logical_packages || item.logical_packages.contract_version !== 1 || !configuredUnit || !supportedUnits.includes(configuredUnit)) return <p className="text-sm text-slate-600">Physical package verification is temporarily unavailable.</p>
  return <form action={form => {
    if (physicalTotal === null || recorded === null || physicalTotal !== recorded) return
    // Zero rows describe no physical packages. Omit them before freezing the
    // actual RPC submission; all remaining groups retain order and exact values.
    const included = groups.map((group, index) => ({ group, index })).filter(({ group, index }) =>
      !/^0+(?:\.0+)?$/.test(String(form.get(`group_${index}_${group.kind === 'unopened' ? 'count' : 'remaining'}`))))
    if (included.length === groups.length) return submit(form)
    const normalized = new FormData()
    for (const [name, value] of form.entries()) normalized.append(name, value)
    const names = ['kind', 'unit', 'count', 'capacity', 'remaining']
    for (let index = 0; index < groups.length; index++) for (const name of names) normalized.delete(`group_${index}_${name}`)
    included.forEach(({ index }, next) => { for (const name of names) { const value = form.get(`group_${index}_${name}`); if (typeof value === 'string') normalized.append(`group_${next}_${name}`, value) } })
    normalized.set('group_count', String(included.length))
    return submit(normalized)
  }} onInput={event => {
    if (Array.from(event.currentTarget.querySelectorAll<HTMLInputElement>('input[type="number"]')).some(input => !input.validity.valid)) { setPhysicalTotal(null); return }
    const data = new FormData(event.currentTarget)
    let total = BigInt(0)
    for (let index = 0; index < groups.length; index++) {
      const count = String(data.get(`group_${index}_count`) ?? '')
      const contents = scale(String(data.get(`group_${index}_${groups[index].kind === 'unopened' ? 'capacity' : 'remaining'}`) ?? ''))
      const capacityText = String(data.get(`group_${index}_capacity`) ?? '')
      const capacity = capacityText ? scale(capacityText) : null
      if (!/^\d{1,10}$/.test(count) || contents === null || capacityText && (capacity === null || capacity <= BigInt(0)) || capacity !== null && contents > capacity) { setPhysicalTotal(null); return }
      total += BigInt(count) * contents
    }
    setPhysicalTotal(total)
  }} className="space-y-4">
    <input type="hidden" name="branch_id" value={item.branch_id}/><input type="hidden" name="inventory_item_id" value={item.inventory_item_id}/>
    <input type="hidden" name="idempotency_key" value={requestKey}/><input type="hidden" name="expected_balance" value={item.quantity_on_hand}/>
    <input type="hidden" name="configured_package_unit" value={configuredUnit}/>
    <input type="hidden" name="expected_version" value={item.logical_packages.version}/><input type="hidden" name="group_count" value={groups.length}/>
    <h3 className="text-lg font-bold text-[#17365d]">Verify Existing Packages</h3>
    <p className="text-sm leading-6 text-slate-600">Record the packages you physically counted. Their contents must total exactly <strong>{inventoryQuantity(item.quantity_on_hand)} {base}</strong>. Recorded stock will stay unchanged.</p>
    <p className="text-sm leading-6 text-slate-600">Enter unopened {packageName}s, then use Add opened {packageName} for any remaining contents. Check the capacity on each package; older packages may differ.</p>
    <output aria-live="polite" className="block rounded-lg bg-slate-50 p-3 text-sm font-semibold">{physicalTotal === null ? 'Enter your physical count to compare with recorded stock.' : `Physical total: ${physicalText} ${base}. ${physicalTotal === recorded ? 'Matches recorded balance.' : 'Does not match recorded balance.'}`}</output>
    <fieldset className="space-y-4"><legend className="sr-only">Physical package evidence</legend>
      {groups.map((group, index) => <fieldset key={group.id} className="min-w-0 space-y-3 rounded-lg border border-slate-200 p-3"><legend className="px-1 text-sm font-semibold">{group.kind === 'unopened' ? `Unopened ${packageName}s` : `Opened ${packageName}`}</legend>
        <details><summary className="order-disclosure cursor-pointer py-2 text-sm font-semibold text-slate-600">Advanced: original capacity and condition</summary><div className="grid gap-3 sm:grid-cols-2"><label className="text-sm font-semibold">Condition<select className={`order-select ${field}`} name={`group_${index}_kind`} value={group.kind} onChange={event => { setPhysicalTotal(null); setGroups(current => current.map(row => row.id === group.id ? { ...row, kind: event.target.value as 'unopened' | 'opened' } : row)) }}><option value="unopened">Unopened packages</option><option value="opened">One opened package</option></select></label>
          <div className="text-sm font-semibold">Configured package unit<input type="hidden" name={`group_${index}_unit`} value={configuredUnit}/><span className={`${field} block bg-slate-50`}>{inventoryUnit(configuredUnit)}</span></div></div>
        <label className="block text-sm font-semibold">Original capacity ({base})<input className={field} name={`group_${index}_capacity`} type="number" min={item.base_unit === 'milliliter' ? 0.0001 : 1} max={9999999999.9999} step={item.base_unit === 'milliliter' ? 0.0001 : 1} defaultValue={item.units_per_reporting_unit} required={group.kind === 'unopened'}/><span className="mt-1 block text-xs font-normal text-slate-500">Current configuration is shown as a starting point. Check the original label; edit for older packages. For an opened package only, leave blank if its original capacity is unknown.</span></label></details>
          {group.kind === 'unopened' ? <label className="block text-sm font-semibold">Unopened {packageName}s<input className={field} name={`group_${index}_count`} type="number" min={0} max={9999999999} step={1} required/></label> : <label className="block text-sm font-semibold">{base} remaining in opened {packageName}<input type="hidden" name={`group_${index}_count`} value="1"/><input className={field} name={`group_${index}_remaining`} type="number" min={0} max={9999999999.9999} step={item.base_unit === 'milliliter' ? 0.0001 : 1} required/></label>}
        <button type="button" className="min-h-10 rounded px-2 text-sm font-semibold text-red-700 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-700" onClick={() => { setPhysicalTotal(null); setGroups(current => current.filter(row => row.id !== group.id)) }}>Remove group {index + 1}</button>
      </fieldset>)}
      <button type="button" disabled={groups.length >= 100} className="min-h-11 rounded-lg border border-teal-300 px-4 text-sm font-semibold text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 disabled:opacity-50" onClick={() => { const id = nextId.current++; setGroups(current => [...current, { id, kind: 'unopened' }]); setPhysicalTotal(null) }}>Add package group</button>
      <button type="button" disabled={groups.length >= 100} className="ml-2 min-h-11 rounded-lg border border-slate-300 px-3 text-sm font-semibold" onClick={() => { const id = nextId.current++; setGroups(current => [...current, { id, kind: 'opened' }]); setPhysicalTotal(null) }}>Add opened {packageName}</button>
      {!groups.length ? <p className="text-sm text-slate-600">No packages or contents remain. This count can only verify zero recorded stock.</p> : null}
      <label className="block text-sm font-semibold">Notes (optional)<textarea className={field} name="notes" rows={2} maxLength={1800} placeholder="Any useful details about this count"/></label>
      <label className="flex items-start gap-3 text-sm leading-6 text-slate-700"><input className="mt-1 size-4 shrink-0 accent-teal-700" type="checkbox" name="physically_verified" value="yes" required/><span>I checked these physical packages and their remaining contents.</span></label>
      <button disabled={physicalTotal === null || recorded === null || physicalTotal !== recorded} className="min-h-11 rounded-lg bg-teal-700 px-4 font-semibold text-white hover:bg-teal-800 disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">Verify package count</button>
    </fieldset>
  </form>
}
