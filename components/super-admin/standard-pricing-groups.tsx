'use client'
import { useActionState, useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import type { StandardPricing, PricingGroup } from '../../lib/super-admin/standard-pricing'
import type { CoverageTier, DocumentRate } from '../../lib/super-admin/global-configuration'
import { updateStandardPricing } from '../../app/super-admin/configuration/standard-pricing-actions'
import { StatusNotice } from '../ui/status-notice'
const names = { bw_base: 'B&W Base Page Pricing', bw_visual: 'B&W Visual Coverage Pricing', colored: 'Colored Print Pricing' }
const descriptions = { bw_base: 'Minimum ≤20%; Quarter ≤35%; Half ≤50%; Whole >50%.', bw_visual: 'Quarter 8.58–13.29%; Medium 13.30–19.95%; Whole 19.96–100%.', colored: 'Minimum ≤17.29%; Quarter 17.30–26.73%; Medium 26.74–40.97%; Whole 40.98–100%.' }
const display = (n: number) => `₱${n.toFixed(2)}`
function GroupEditor({ group }: { group: PricingGroup }) {
  const router = useRouter(), dialog = useRef<HTMLDialogElement>(null), form = useRef<HTMLFormElement>(null)
  const confirmed = useRef(false), inFlight = useRef(false)
  const [base, setBase] = useState(group.base.toFixed(2)), [surcharge, setSurcharge] = useState(group.surcharge.toFixed(2))
  const [provisional, setProvisional] = useState(group.rates.some(r => r.is_provisional) ? 'true' : 'false')
  const [edited, setEdited] = useState(false)
  const [state, action, pending] = useActionState(async (previous: { status: 'idle' | 'success' | 'error'; message: string }, data: FormData) => {
    try { const result = await updateStandardPricing(previous, data); setEdited(false); if (result.status === 'success') router.refresh(); return result }
    finally { inFlight.current = false }
  }, { status: 'idle' as const, message: '' })
  const valid = /^(?:0|[1-9]\d{0,9})(?:\.\d{1,2})?$/.test(base) && /^(?:0|[1-9]\d{0,9})(?:\.\d{1,2})?$/.test(surcharge)
  const previews = group.rates.map((_, i) => (Math.round(Number(base) * 100) + i * Math.round(Number(surcharge) * 100)) / 100)
  const labels = group.group === 'bw_visual' ? ['Quarter Visual', 'Medium Visual', 'Whole Visual'] : ['Minimum', 'Quarter', group.group === 'bw_base' ? 'Half' : 'Medium', 'Whole']
  const title = group.paper_size ? group.paper_size === 'a4' || group.paper_size === 'a5' ? group.paper_size.toUpperCase() : group.paper_size === 'short' ? 'Short' : 'Long' : names[group.group]
  const inputClass = 'mt-1 min-h-10 w-full rounded-lg border border-slate-300 px-3 text-sm focus-visible:outline-teal-700'
  return <form ref={form} action={action} aria-busy={pending} onSubmit={event => {
    if (inFlight.current) { event.preventDefault(); return }
    if (!confirmed.current) { event.preventDefault(); dialog.current?.showModal(); return }
    confirmed.current = false; inFlight.current = true
  }} className="rounded-xl border border-slate-200 p-4">
    <h4 className="font-bold text-[#17365d]">{title}</h4>
    <p className="mt-1 text-xs text-slate-500">{group.rates.every(r => !r.is_provisional) ? 'Approved' : 'Provisional'}{group.paper_size === 'a4' ? ' · Shared across applicable paper stocks' : ''}</p>
    <input type="hidden" name="group" value={group.group} /><input type="hidden" name="paper_size" value={group.paper_size ?? ''} /><input type="hidden" name="expected" value={JSON.stringify(group.rates)} /><input type="hidden" name="confirmed" value="true" />
    <fieldset disabled={pending} className="mt-3 grid gap-3 sm:grid-cols-2">
      <legend className="sr-only">{title} pricing inputs</legend>
      <label className="text-sm">Base Price<input name="base" type="number" min="0" max="9999999999.99" step="0.01" required value={base} onChange={e => { setBase(e.target.value); setEdited(true) }} className={inputClass} /></label>
      <label className="text-sm">Surcharge<input name="surcharge" type="number" min="0" max="9999999999.99" step="0.01" required value={surcharge} onChange={e => { setSurcharge(e.target.value); setEdited(true) }} className={inputClass} /></label>
      <label className="text-sm">Approval state<select name="is_provisional" value={provisional} onChange={e => { setProvisional(e.target.value); setEdited(true) }} className={inputClass}><option value="false">Approved</option><option value="true">Provisional</option></select></label>
    </fieldset>
    <dl className="mt-4 grid grid-cols-2 gap-2 text-sm">{labels.map((name, i) => <div key={name}><dt className="text-slate-500">{name}</dt><dd className="font-semibold">{valid && previews[i] <= 9999999999.99 ? display(previews[i]) : 'Invalid amount'}</dd></div>)}</dl>
    {!edited && state.message ? <StatusNotice tone={state.status === 'success' ? 'success' : 'error'} className="mt-3">{state.message}</StatusNotice> : null}
    <button disabled={pending || !valid || previews.some(n => n > 9999999999.99)} className="mt-4 min-h-10 rounded-lg bg-teal-700 px-4 text-sm font-semibold text-white disabled:opacity-50">{pending ? 'Saving…' : 'Review and Save'}</button>
    <dialog ref={dialog} aria-label={`Confirm ${title} pricing`} className="m-auto max-w-md rounded-xl p-6 backdrop:bg-slate-900/40"><h5 className="font-bold text-[#17365d]">Confirm {title}</h5><p className="mt-2 text-sm">These prices apply to eligible future and unlocked calculations.</p><ul className="mt-3 text-sm">{labels.map((name, i) => <li key={name}>{name}: {display(group.rates[i].amount)} → {display(previews[i])}</li>)}</ul><p className="mt-2 text-sm">{provisional === 'true' ? 'Provisional' : 'Approved'}</p><div className="mt-4 flex gap-3"><button type="button" onClick={() => dialog.current?.close()} className="min-h-10 rounded-lg border px-4">Cancel</button><button type="button" disabled={pending} onClick={() => { if (inFlight.current) return; dialog.current?.close(); confirmed.current = true; form.current?.requestSubmit() }} className="min-h-10 rounded-lg bg-teal-700 px-4 text-white">Confirm Save</button></div></dialog>
  </form>
}
export function StandardPricingGroups({ pricing, rates, tiers }: { pricing: StandardPricing | null; rates: DocumentRate[]; tiers: CoverageTier[] }) {
  const fixed = rates.filter(r => ['bw_blank', 'bw_logo', 'colored_blank'].includes(tiers.find(t => t.id === r.coverage_tier_id)?.tier_code ?? ''))
  const section = (code: keyof typeof names) => <div key={code} className="min-w-0"><h3 className="font-bold text-[#17365d]">{names[code]}</h3><p className="mt-1 text-sm text-slate-500">{descriptions[code]}</p><div className={code === 'colored' ? 'mt-4 grid gap-4 lg:grid-cols-2' : 'mt-4 grid gap-4'}>{pricing?.groups.filter(g => g.group === code).map(g => <GroupEditor key={JSON.stringify(g)} group={g} />)}</div>{code !== 'bw_visual' ? <div className="mt-4 border-t border-slate-100 pt-3"><p className="font-semibold text-[#17365d]">Fixed rates</p><ul className="mt-2 text-sm">{fixed.filter(r => r.service_code === (code === 'colored' ? 'colored_print' : 'bw_print')).map(r => <li key={r.id}>{tiers.find(t => t.id === r.coverage_tier_id)?.display_name}{r.paper_size ? ` · ${r.paper_size.toUpperCase()}` : ''}: {display(r.amount)} · Fixed</li>)}</ul></div> : null}</div>
  return <section id="standard-pricing" className="space-y-4"><h2 className="text-xl font-bold text-[#17365d]">Standard Pricing</h2>{!pricing ? <StatusNotice tone="error">Standard Pricing configuration is temporarily unavailable.</StatusNotice> : null}<article aria-label="B&W Print Pricing" className="grid gap-6 rounded-xl border border-slate-200 bg-white p-4 sm:p-5 lg:grid-cols-2">{section('bw_base')}{section('bw_visual')}</article><article className="rounded-xl border border-slate-200 bg-white p-4 sm:p-5">{section('colored')}</article></section>
}
