'use client'

import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'
import { reconcileInventoryPackagesAction, type PackageReconciliationState } from '../../app/super-admin/inventory/package-action'
import type { InventoryBalance } from '../../lib/super-admin/inventory-administration'
import { inventoryQuantity, inventoryUnit } from '../../lib/inventory/unit-presentation'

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
    if (result.outcome === 'verified') onSuccess(result.message)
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
    const resolved = attempt.result.outcome === 'rejected' || attempt.result.outcome === 'recorded' || attempt.result.outcome === 'verified'
    return <section className="space-y-4" aria-busy={attempt.pending}>
      <h3 className="text-lg font-bold text-[#17365d]">Saved physical count</h3>
      <p className="text-sm text-slate-700">Original stock: {saved.get('expected_balance')} {inventoryUnit(item.base_unit, 2)}. Package unit: {saved.get('configured_package_unit')}. This saved count stays unchanged when inventory refreshes.</p>
      <p className="whitespace-pre-wrap break-words text-sm text-slate-700">Evidence: {saved.get('evidence')}</p>
      {Array.from({ length: Number(saved.get('group_count')) }, (_, index) => <p key={index} className="text-sm text-slate-700">Group {index + 1}: {saved.get(`group_${index}_kind`)}, {saved.get(`group_${index}_count`)} {saved.get(`group_${index}_unit`)}; original capacity {saved.get(`group_${index}_capacity`) || 'unknown'}; remaining {saved.get(`group_${index}_remaining`) || saved.get(`group_${index}_capacity`)}.</p>)}
      {attempt.pending ? <p role="status">Verifying the saved request…</p> : <>
        <StatusNotice tone={attempt.result.status === 'success' ? 'success' : 'error'}>{attempt.result.message}</StatusNotice>
        {!resolved ? <p className="text-sm text-slate-700">The original outcome is unresolved. Retry this saved request before starting another physical count.</p> : null}
        {attempt.result.outcome !== 'rejected' && attempt.result.outcome !== 'verified' ? <button type="button" className={field} onClick={() => { void owner.retry(scope, onSuccess) }}>Retry saved request</button> : null}
        {resolved ? <button type="button" className={field} onClick={() => owner.begin(scope)}>Start a separate physical count</button> : null}
      </>}
    </section>
  }
  const request = session?.request ?? requestKey
  return <PackageCountEditor key={`${scope}:${request}`} item={item} requestKey={request} submit={form => owner.submit(scope, request, form, onSuccess)} />
}

function PackageCountEditor({ item, requestKey, submit }: { item: InventoryBalance; requestKey: string; submit: (form: FormData) => Promise<void> }) {
  const [groups, setGroups] = useState<Array<{ id: number; kind: 'unopened' | 'opened' }>>([{ id: 0, kind: 'unopened' }])
  const nextId = useRef(1)
  const base = item.base_unit === 'milliliter' ? 'mL' : inventoryUnit(item.base_unit, 2)
  const configuredUnit = item.reporting_unit
  const supportedUnits = item.base_unit === 'milliliter' ? ['bottle', 'pack', 'cartridge'] : item.base_unit === 'sheet' ? ['ream'] : item.base_unit === 'piece' ? ['pack'] : []
  if (!item.logical_packages || item.logical_packages.contract_version !== 1 || !configuredUnit || !supportedUnits.includes(configuredUnit)) return <p className="text-sm text-slate-600">Physical package verification is temporarily unavailable.</p>
  return <form action={submit} className="space-y-4">
    <input type="hidden" name="branch_id" value={item.branch_id}/><input type="hidden" name="inventory_item_id" value={item.inventory_item_id}/>
    <input type="hidden" name="idempotency_key" value={requestKey}/><input type="hidden" name="expected_balance" value={item.quantity_on_hand}/>
    <input type="hidden" name="configured_package_unit" value={configuredUnit}/>
    <input type="hidden" name="expected_version" value={item.logical_packages.version}/><input type="hidden" name="group_count" value={groups.length}/>
    <h3 className="text-lg font-bold text-[#17365d]">Verify physical packages</h3>
    <p className="text-sm leading-6 text-slate-600">Record the packages you physically counted. Their contents must total exactly <strong>{inventoryQuantity(item.quantity_on_hand)} {base}</strong>. Recorded stock will stay unchanged.</p>
    <p className="text-sm leading-6 text-slate-600">Use separate groups for different original capacities. Check each capacity against the package label or receiving evidence; older packages can differ from the current configuration.</p>
    <fieldset className="space-y-4"><legend className="sr-only">Physical package evidence</legend>
      {groups.map((group, index) => <fieldset key={group.id} className="min-w-0 space-y-3 rounded-lg border border-slate-200 p-3"><legend className="px-1 text-sm font-semibold">Package group {index + 1}</legend>
        <div className="grid gap-3 sm:grid-cols-2"><label className="text-sm font-semibold">Condition<select className={field} name={`group_${index}_kind`} value={group.kind} onChange={event => setGroups(current => current.map(row => row.id === group.id ? { ...row, kind: event.target.value as 'unopened' | 'opened' } : row))}><option value="unopened">Unopened packages</option><option value="opened">One opened package</option></select></label>
          <div className="text-sm font-semibold">Configured package unit<input type="hidden" name={`group_${index}_unit`} value={configuredUnit}/><span className={`${field} block bg-slate-50`}>{inventoryUnit(configuredUnit)}</span></div></div>
        <div className="grid gap-3 sm:grid-cols-2"><label className="text-sm font-semibold">Original capacity ({base})<input className={field} name={`group_${index}_capacity`} type="number" min={item.base_unit === 'milliliter' ? 0.0001 : 1} max={9999999999.9999} step={item.base_unit === 'milliliter' ? 0.0001 : 1} defaultValue={item.units_per_reporting_unit} required={group.kind === 'unopened'}/>{group.kind === 'opened' ? <span className="mt-1 block text-xs font-normal text-slate-500">Leave blank only if the original capacity is unknown.</span> : null}</label>
          {group.kind === 'unopened' ? <label className="text-sm font-semibold">Unopened count<input className={field} name={`group_${index}_count`} type="number" min={1} max={9999999999} step={1} required defaultValue={1}/></label> : <label className="text-sm font-semibold">Contents remaining ({base})<input type="hidden" name={`group_${index}_count`} value="1"/><input className={field} name={`group_${index}_remaining`} type="number" min={item.base_unit === 'milliliter' ? 0.0001 : 1} max={9999999999.9999} step={item.base_unit === 'milliliter' ? 0.0001 : 1} required/></label>}</div>
        <button type="button" className="min-h-10 rounded px-2 text-sm font-semibold text-red-700 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-700" onClick={() => setGroups(current => current.filter(row => row.id !== group.id))}>Remove group {index + 1}</button>
      </fieldset>)}
      <button type="button" disabled={groups.length >= 100} className="min-h-11 rounded-lg border border-teal-300 px-4 text-sm font-semibold text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 disabled:opacity-50" onClick={() => { const id = nextId.current++; setGroups(current => [...current, { id, kind: 'unopened' }]) }}>Add package group</button>
      {!groups.length ? <p className="text-sm text-slate-600">No packages or contents remain. This count can only verify zero recorded stock.</p> : null}
      <label className="block text-sm font-semibold">Physical count evidence<textarea className={field} name="evidence" rows={3} maxLength={2000} required placeholder="Count date, package labels or receiving references, and how remaining contents were checked"/></label>
      <label className="flex items-start gap-3 text-sm leading-6 text-slate-700"><input className="mt-1 size-4 shrink-0 accent-teal-700" type="checkbox" name="physically_verified" value="yes" required/><span>I checked these physical packages and their remaining contents.</span></label>
      <button className="min-h-11 rounded-lg bg-teal-700 px-4 font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">Verify package count</button>
    </fieldset>
  </form>
}
