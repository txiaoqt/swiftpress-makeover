'use client'

import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { useUnifiedOrder } from '../../../../../components/order/unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'

import { useEffect, useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import { tarpaulinOrientationLabels, type TarpaulinCatalog } from '../../../../../lib/order/registered-customer-tarpaulin'
import { saveTarpaulinConfiguration } from './tarpaulin-actions'
import { unifiedTarpaulinSelectionKey } from '../../../../../lib/order/unified-order-state'

export function TarpaulinConfigurationForm({ catalog, fileId = null }: { catalog: TarpaulinCatalog; fileId?: string | null }) {
  const router = useRouter()
  const unified = useUnifiedOrder()
  const staged = unified?.tarpaulinDraft
  const stageTarpaulin = unified?.stageTarpaulin
  const unsavedEdit = useRef(false)
  const inFlight = useRef(false)
  const [quantity, setQuantity] = useState(staged?.quantity ?? Number(initialQuantity(catalog.draft?.quantity, catalog.settings.maximum_quantity)))
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState('')
  const [sizeId, setSizeId] = useState(staged?.sizeId ?? catalog.draft?.size_id ?? catalog.sizes[0]?.id ?? '')
  const [materialId, setMaterialId] = useState(staged?.materialId ?? catalog.draft?.material_id ?? catalog.materials.find((m) => m.is_default)?.id ?? '')
  const [landscape, setLandscape] = useState(staged?.landscape ?? catalog.draft?.landscape ?? false)
  const [layout, setLayout] = useState(staged?.layout ?? catalog.draft?.layout_design ?? false)
  const [instructions, setInstructions] = useState(staged?.instructions ?? catalog.draft?.layout_design_instructions ?? '')
  const [eyelets, setEyelets] = useState(staged?.eyelets ?? catalog.draft?.eyelets ?? catalog.addons.find(a =>
    ['four_corner_eyelets', 'perimeter_eyelets'].includes(a.code) && a.is_default)?.code ?? '')
  const [hemming, setHemming] = useState(staged?.hemming ?? catalog.draft?.hemming ?? false)
  useEffect(() => {
    if (!unsavedEdit.current) return
    stageTarpaulin?.({ sizeId, materialId, quantity, landscape, layout, instructions, eyelets, hemming })
  }, [stageTarpaulin, sizeId, materialId, quantity, landscape, layout, instructions, eyelets, hemming])

  const selection = unifiedTarpaulinSelectionKey(catalog.submission_id, fileId, {
    size_id: sizeId, material_id: materialId, landscape, quantity, eyelets: eyelets as 'four_corner_eyelets' | 'perimeter_eyelets',
    hemming, layout_design: layout, layout_design_instructions: layout ? instructions : null,
  })
  const saveState = useConfigurationSave(catalog.submission_id, selection,
    catalog.draft ? unifiedTarpaulinSelectionKey(catalog.submission_id, fileId, catalog.draft) : null,
    { confirmedCurrent: unified?.current, invalidate: unified?.current ? unified.invalidate : undefined, reconcile: unified && !unified.current && !unified.frozen ? unified.recheck : undefined })
  const selectionChanged = unified?.selectionChanged
  useEffect(() => { selectionChanged?.(selection) }, [selectionChanged, selection])
  const size = catalog.sizes.find((s) => s.id === sizeId)
  const available = catalog.rates.some((r) => r.size_id === sizeId && r.material_id === materialId)
  const inputClass = 'mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4 text-slate-950 outline-none focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30'
  async function submit(form: FormData) {
    if (inFlight.current || !available || !saveState.needsSave) return
    const request = { selection }
    if (unified?.start(request) === false) return
    inFlight.current = true; setBusy(true); setMessage('')
    try {
      const result = await saveTarpaulinConfiguration(catalog.submission_id, {
        size_id: sizeId, material_id: materialId, landscape, quantity: Number(form.get('quantity')),
        eyelets: form.get('eyelets') as 'four_corner_eyelets' | 'perimeter_eyelets',
        hemming: form.get('hemming') === 'on', layout_design: layout, layout_design_instructions: layout ? instructions : null,
      })
      if (result.reviewPath) {
        saveState.markSaved()
        unsavedEdit.current = false
        unified?.clearTarpaulin?.()
        if (unified) unified.saved(request)
        else router.push(result.reviewPath)
      }
      else setMessage(result.error ?? 'Unable to save configuration.')
    } catch { setMessage('Unable to save configuration. Please try again.') }
    finally { inFlight.current = false; setBusy(false); unified?.finish(request) }
  }
  return <form action={unified ? undefined : submit} onSubmit={unified ? event => {
    event.preventDefault()
    // Capture the accepted controls before start() disables the form. Inline writes
    // must settle independently of React's form-action/reset transition and RSC refresh.
    void submit(new FormData(event.currentTarget))
  } : undefined} onChange={() => { unsavedEdit.current = true; setMessage('') }} aria-busy={busy}>
    <div className="mt-8 rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
    <section aria-labelledby="tarpaulin-details-heading">
      <h2 id="tarpaulin-details-heading" className="text-2xl font-bold text-[#19285f]">Tarpaulin Details</h2>
      <p className="mt-2 text-sm leading-6 text-slate-600">Select the size, orientation, material, and quantity for your tarpaulin.</p>
      <div className="mt-5 grid gap-5 sm:grid-cols-2">
        <label className="font-semibold">Fixed size<select className={`order-select ${inputClass}`} value={sizeId} onChange={(e) => setSizeId(e.target.value)} required>{catalog.sizes.map((s) => <option key={s.id} value={s.id}>{s.display_label}</option>)}</select></label>
        <label className="font-semibold">Orientation<select className={`order-select ${inputClass}`} value={String(landscape)} onChange={(e) => setLandscape(e.target.value === 'true')}><option value="false">{tarpaulinOrientationLabels.portrait}</option><option value="true">{tarpaulinOrientationLabels.landscape}</option></select></label>
        <label className="font-semibold">Material<select className={`order-select ${inputClass}`} value={materialId} onChange={(e) => setMaterialId(e.target.value)} required><option value="" disabled>Select material</option>{catalog.materials.map((m) => <option key={m.id} value={m.id} disabled={!catalog.rates.some((r) => r.size_id === sizeId && r.material_id === m.id)}>{m.display_name}{m.is_default ? ' (Default)' : ''}</option>)}</select></label>
        <label className="font-semibold">Quantity<PositiveQuantityInput className={inputClass} name="quantity" min={1}  value={quantity} required onValueChange={value => { setQuantity(Number(value)) }} max={catalog.settings.maximum_quantity} /></label>
      </div>
      {size ? <div className="mt-5 rounded-lg border border-blue-100 bg-blue-50/60 px-4 py-3 text-[#19285f]"><p className="text-sm font-medium">Final size</p><p className="mt-1 font-semibold">{landscape ? size.long_side_ft : size.short_side_ft} ft wide × {landscape ? size.short_side_ft : size.long_side_ft} ft high</p></div> : null}
    </section>

    <section className="mt-7 border-t border-slate-200 pt-7" aria-labelledby="finishing-options-heading">
      <div>
        <h2 id="finishing-options-heading" className="text-2xl font-bold text-[#19285f]">Finishing Options</h2>
        <p className="mt-2 text-sm leading-6 text-slate-600">Choose any finishing options for your tarpaulin.</p>
      </div>

      <fieldset className="mt-5">
        <legend className="font-semibold text-slate-900">Eyelets</legend>
        <div className="mt-4 grid gap-4 sm:grid-cols-2">
          {catalog.addons.filter((a) => ['four_corner_eyelets', 'perimeter_eyelets'].includes(a.code)).map((a) => <label key={a.code} className="flex min-h-16 cursor-pointer items-start gap-3 rounded-lg border border-slate-300 p-4 transition hover:border-blue-400 has-[:checked]:border-blue-600 has-[:checked]:bg-[#edf0ff] has-[:checked]:ring-2 has-[:checked]:ring-blue-600/15">
            <input className="mt-1 size-4 accent-blue-600 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2" type="radio" name="eyelets" value={a.code} checked={eyelets === a.code} onChange={() => setEyelets(a.code)} required />
            <span><span className="block font-semibold text-slate-900">{a.display_name}</span><span className="mt-1 block text-sm text-slate-600">{a.code === 'four_corner_eyelets' ? 'Included' : `₱${a.amount} per additional eyelet`}</span></span>
          </label>)}
        </div>
      </fieldset>

      <div className="mt-4 space-y-4">
        {catalog.addons.some((a) => a.code === 'hemming_all_sides') ? <label className="flex min-h-16 cursor-pointer items-start gap-3 rounded-lg border border-slate-300 p-4 transition hover:border-blue-400 has-[:checked]:border-blue-600 has-[:checked]:bg-[#edf0ff] has-[:checked]:ring-2 has-[:checked]:ring-blue-600/15">
          <input className="mt-1 size-4 accent-blue-600 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2" type="checkbox" name="hemming" checked={hemming} onChange={e => setHemming(e.target.checked)} />
          <span className="flex flex-1 flex-col gap-1 sm:flex-row sm:items-start sm:justify-between sm:gap-4"><span><span className="block font-semibold text-slate-900">Hemming all sides</span><span className="block text-sm text-slate-600">Reinforces all edges of the tarpaulin.</span></span><span className="text-sm font-medium text-slate-600 sm:text-right">₱{catalog.addons.find((a) => a.code === 'hemming_all_sides')?.amount} per linear foot</span></span>
        </label> : null}
        {catalog.addons.some((a) => a.code === 'layout_design') ? <label className="flex min-h-16 cursor-pointer items-start gap-3 rounded-lg border border-slate-300 p-4 transition hover:border-blue-400 has-[:checked]:border-blue-600 has-[:checked]:bg-[#edf0ff] has-[:checked]:ring-2 has-[:checked]:ring-blue-600/15">
          <input className="mt-1 size-4 accent-blue-600 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2" type="checkbox" name="layout" checked={layout} onChange={(e) => setLayout(e.target.checked)} />
          <span className="flex flex-1 flex-col gap-1 sm:flex-row sm:items-start sm:justify-between sm:gap-4"><span><span className="block font-semibold text-slate-900">Layout / Design</span><span className="block text-sm leading-5 text-slate-600">Staff will prepare your tarpaulin artwork based on your instructions.<br />You may request revisions until you approve the final design.</span></span><span className="text-sm font-medium text-slate-600 sm:text-right">₱{catalog.addons.find((a) => a.code === 'layout_design')?.amount} one-time design fee per order</span></span>
        </label> : null}
        {layout && catalog.addons.some((a) => a.code === 'layout_design') ? <div>
          <label htmlFor="layout-design-instructions" className="font-semibold text-slate-900">Layout / Design Instructions</label>
          <p id="layout-design-instructions-help" className="mt-1 text-sm leading-6 text-slate-600">Describe how you want the artwork prepared, including text, colors, placement, and other design requests.</p>
          <textarea id="layout-design-instructions" name="layout_design_instructions" aria-describedby="layout-design-instructions-help" className={`${inputClass} min-h-32 py-3`} maxLength={1000} value={instructions} onChange={(e) => setInstructions(e.target.value)} placeholder="Example: Use a green theme, place the logo at the top, and make the event title larger." />
        </div> : null}
      </div>
    </section>

    <p className="mt-6 rounded-lg border border-slate-200 bg-slate-50 px-4 py-3 text-sm leading-6 text-slate-600">Recommended resolution: {catalog.settings.recommended_resolution_dpi} DPI. You will review the exact accepted artwork and itemized price before payment.</p>
    {!available ? <p role="alert" className="mt-4 rounded-lg border border-red-300 bg-red-50 p-3 text-sm text-red-950">No active fixed rate is available for this size and material. Choose another combination.</p> : null}
    {message ? <p role="alert" className="mt-4 rounded-lg border border-red-300 bg-red-50 p-3 text-sm text-red-950">{message}</p> : null}
    </div>
    <div className="mx-auto mt-4 w-full max-w-xl">
      <button hidden={!!unified && !message} disabled={busy || !available || !saveState.needsSave} className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold !text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">{busy ? 'Calculating price…' : (unified ? 'Update Itemized Cost' : 'Save Configuration and Review')}</button>
    </div>
  </form>
}
