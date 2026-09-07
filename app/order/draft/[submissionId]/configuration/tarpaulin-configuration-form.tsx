'use client'

import { useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import type { TarpaulinCatalog } from '../../../../../lib/order/registered-customer-tarpaulin'
import { saveTarpaulinConfiguration } from './tarpaulin-actions'

export function TarpaulinConfigurationForm({ catalog }: { catalog: TarpaulinCatalog }) {
  const router = useRouter()
  const inFlight = useRef(false)
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState('')
  const [sizeId, setSizeId] = useState(catalog.draft?.size_id ?? catalog.sizes[0]?.id ?? '')
  const [materialId, setMaterialId] = useState(catalog.draft?.material_id ?? catalog.materials.find((m) => m.is_default)?.id ?? '')
  const [landscape, setLandscape] = useState(catalog.draft?.landscape ?? false)
  const size = catalog.sizes.find((s) => s.id === sizeId)
  const available = catalog.rates.some((r) => r.size_id === sizeId && r.material_id === materialId)
  const inputClass = 'mt-2 min-h-12 w-full rounded-xl border border-slate-300 bg-white px-3 text-slate-900 focus:outline-2 focus:outline-blue-600'
  async function submit(form: FormData) {
    if (inFlight.current) return
    inFlight.current = true; setBusy(true); setMessage('')
    try {
      const result = await saveTarpaulinConfiguration(catalog.submission_id, {
        size_id: sizeId, material_id: materialId, landscape, quantity: Number(form.get('quantity')),
        eyelets: form.get('eyelets') as 'four_corner_eyelets' | 'perimeter_eyelets',
        hemming: form.get('hemming') === 'on', layout_design: form.get('layout') === 'on',
      })
      if (result.reviewPath) router.push(result.reviewPath)
      else setMessage(result.error ?? 'Unable to save configuration.')
    } catch { setMessage('Unable to save configuration. Please try again.') }
    finally { inFlight.current = false; setBusy(false) }
  }
  return <form action={submit} onChange={() => setMessage('')} aria-busy={busy} className="mt-6 space-y-6 rounded-2xl border border-slate-200 p-5 shadow-sm sm:p-8">
    <section className="space-y-5" aria-labelledby="tarpaulin-details-heading">
      <h2 id="tarpaulin-details-heading" className="text-xl font-bold text-[#19285f]">Tarpaulin Details</h2>
      <div className="grid gap-5 sm:grid-cols-2">
        <label className="font-semibold">Fixed size<select className={inputClass} value={sizeId} onChange={(e) => setSizeId(e.target.value)} required>{catalog.sizes.map((s) => <option key={s.id} value={s.id}>{s.display_label}</option>)}</select></label>
        <label className="font-semibold">Orientation<select className={inputClass} value={String(landscape)} onChange={(e) => setLandscape(e.target.value === 'true')}><option value="false">Portrait · short side wide</option><option value="true">Landscape · long side wide</option></select></label>
        <label className="font-semibold">Material<select className={inputClass} value={materialId} onChange={(e) => setMaterialId(e.target.value)} required><option value="" disabled>Select material</option>{catalog.materials.map((m) => <option key={m.id} value={m.id} disabled={!catalog.rates.some((r) => r.size_id === sizeId && r.material_id === m.id)}>{m.display_name}{m.is_default ? ' (Default)' : ''}</option>)}</select></label>
        <label className="font-semibold">Quantity<input className={inputClass} name="quantity" type="number" min={1} max={catalog.settings.maximum_quantity} step={1} defaultValue={catalog.draft?.quantity ?? 1} required /></label>
      </div>
      {size ? <div className="rounded-xl bg-[#edf0ff] px-4 py-3 text-[#19285f]"><p className="text-sm font-medium">Final size</p><p className="mt-1 font-semibold">{landscape ? size.long_side_ft : size.short_side_ft} ft wide × {landscape ? size.short_side_ft : size.long_side_ft} ft high</p></div> : null}
    </section>

    <section className="space-y-4 border-t border-slate-200 pt-6" aria-labelledby="finishing-options-heading">
      <div>
        <h2 id="finishing-options-heading" className="text-xl font-bold text-[#19285f]">Finishing Options</h2>
        <p className="mt-1 text-sm text-slate-600">Choose any finishing options for your tarpaulin.</p>
      </div>

      <fieldset>
        <legend className="font-semibold text-slate-900">Eyelets</legend>
        <div className="mt-3 grid gap-3 sm:grid-cols-2">
          {catalog.addons.filter((a) => ['four_corner_eyelets', 'perimeter_eyelets'].includes(a.code)).map((a) => <label key={a.code} className="flex min-h-16 cursor-pointer items-start gap-3 rounded-xl border border-slate-200 p-4 transition hover:border-blue-400 has-[:checked]:border-blue-600 has-[:checked]:bg-[#edf0ff] has-[:checked]:ring-2 has-[:checked]:ring-blue-600/15">
            <input className="mt-1 accent-blue-600" type="radio" name="eyelets" value={a.code} defaultChecked={catalog.draft ? catalog.draft.eyelets === a.code : a.is_default} required />
            <span><span className="block font-semibold text-slate-900">{a.display_name}</span><span className="mt-1 block text-sm text-slate-600">{a.code === 'four_corner_eyelets' ? 'Included' : `₱${a.amount} per additional eyelet`}</span></span>
          </label>)}
        </div>
      </fieldset>

      <div className="space-y-3">
        {catalog.addons.some((a) => a.code === 'hemming_all_sides') ? <label className="flex min-h-16 cursor-pointer items-start gap-3 rounded-xl border border-slate-200 p-4 transition hover:border-blue-400 has-[:checked]:border-blue-600 has-[:checked]:bg-[#edf0ff] has-[:checked]:ring-2 has-[:checked]:ring-blue-600/15">
          <input className="mt-1 accent-blue-600" type="checkbox" name="hemming" defaultChecked={catalog.draft?.hemming} />
          <span className="flex flex-1 flex-col gap-1 sm:flex-row sm:items-start sm:justify-between sm:gap-4"><span><span className="block font-semibold text-slate-900">Hemming all sides</span><span className="block text-sm text-slate-600">Reinforces all edges of the tarpaulin.</span></span><span className="text-sm font-medium text-slate-600 sm:text-right">₱{catalog.addons.find((a) => a.code === 'hemming_all_sides')?.amount} per linear foot</span></span>
        </label> : null}
        {catalog.addons.some((a) => a.code === 'layout_design') ? <label className="flex min-h-16 cursor-pointer items-start gap-3 rounded-xl border border-slate-200 p-4 transition hover:border-blue-400 has-[:checked]:border-blue-600 has-[:checked]:bg-[#edf0ff] has-[:checked]:ring-2 has-[:checked]:ring-blue-600/15">
          <input className="mt-1 accent-blue-600" type="checkbox" name="layout" defaultChecked={catalog.draft?.layout_design} />
          <span className="flex flex-1 flex-col gap-1 sm:flex-row sm:items-start sm:justify-between sm:gap-4"><span><span className="block font-semibold text-slate-900">Layout / Design</span><span className="block text-sm leading-5 text-slate-600">Staff prepares the revised artwork after payment.<br />You approve the revision before production starts.</span></span><span className="text-sm font-medium text-slate-600 sm:text-right">₱{catalog.addons.find((a) => a.code === 'layout_design')?.amount} once per submission</span></span>
        </label> : null}
      </div>
    </section>

    <p className="text-sm leading-6 text-slate-600">Recommended resolution: {catalog.settings.recommended_resolution_dpi} DPI. You will review the exact accepted artwork and itemized price before payment.</p>
    {!available ? <p role="status" className="text-sm text-red-700">No active fixed rate is available for this size and material. Choose another combination.</p> : null}
    {message ? <p role="alert" className="text-sm text-red-700">{message}</p> : null}
    <button disabled={busy || !available} className="min-h-12 w-full rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white disabled:opacity-50">{busy ? 'Calculating price…' : 'Save Configuration and Review'}</button>
  </form>
}
