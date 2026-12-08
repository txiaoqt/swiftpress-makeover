'use client'

import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { useUnifiedOrder } from '../../../../../../components/order/unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'
import { useEffect, useRef, useState, useTransition } from 'react'
import { unifiedPhotoSelectionKey } from '../../../../../../lib/order/unified-order-state'
import { useRouter } from 'next/navigation'
import { formatPhp } from '../../../../../../lib/order/registered-customer-book-binding-cost'
import type { PhotoAddOnCode, PhotoConfiguration, PhotoMaterial, PhotoMode } from '../../../../../../lib/order/registered-customer-photo-print'
import { guestDisplayLabel } from '../../../../../../lib/guest/presentation'
import { saveGuestPhotoPrintConfiguration } from './actions'

export function GuestPhotoPrintForm({ configuration, showPricing }: { configuration: PhotoConfiguration; showPricing: boolean }) {
  const router = useRouter()
  const unified = useUnifiedOrder()
  const inFlight = useRef(false)
  const initial = configuration.options.find(option => option.code === configuration.selected_option_code)
  const [mode, setMode] = useState<PhotoMode>(initial?.category ?? 'package')
  const [optionCode, setOptionCode] = useState(initial?.code ?? '')
  const [material, setMaterial] = useState<PhotoMaterial | null>(configuration.selected_material ?? (initial?.category === 'loose_print' ? 'matte' : null))
  const [quantity, setQuantity] = useState(Number(initialQuantity(configuration.quantity)))
  const [addOns, setAddOns] = useState<PhotoAddOnCode[]>(configuration.selected_add_ons)
  const [name, setName] = useState(configuration.name_to_display ?? '')
  const [message, setMessage] = useState('')
  const [transitionPending, start] = useTransition()
  const [inlinePending, setInlinePending] = useState(false)
  const pending = transitionPending || inlinePending
  const selection = unifiedPhotoSelectionKey({ submissionId: configuration.submission_id,
    fileId: configuration.file?.id ?? null, mode, optionCode, material, quantity,
    addOns: mode === 'package' ? addOns : [], nameToDisplay: name })
  const saveState = useConfigurationSave(configuration.submission_id, selection,
    initial ? unifiedPhotoSelectionKey({ submissionId: configuration.submission_id, fileId: configuration.file?.id ?? null,
      mode: initial.category, optionCode: initial.code, material: configuration.selected_material ?? (initial.category === 'loose_print' ? 'matte' : null),
      quantity: configuration.quantity, addOns: configuration.selected_add_ons, nameToDisplay: configuration.name_to_display ?? '' }) : null,
    { confirmedCurrent: unified?.current, invalidate: unified?.current ? unified.invalidate : undefined, reconcile: unified && !unified.current && !unified.frozen ? unified.recheck : undefined })
  const selectionChanged = unified?.selectionChanged
  useEffect(() => { selectionChanged?.(selection) }, [selectionChanged, selection])
  const reconcilePreferences = unified?.reconcilePreferences
  const [lastConfiguration, setLastConfiguration] = useState(configuration)
  if (reconcilePreferences && configuration !== lastConfiguration) {
    setLastConfiguration(configuration)
    const option = configuration.options.find(item => item.code === configuration.selected_option_code)
    setMode(option?.category ?? 'package')
    setOptionCode(option?.code ?? '')
    setMaterial(configuration.selected_material ?? (option?.category === 'loose_print' ? 'matte' : null))
    setQuantity(Number(initialQuantity(configuration.quantity)))
    setAddOns(configuration.selected_add_ons)
    setName(configuration.name_to_display ?? '')
  }
  const options = configuration.options.filter(option => option.category === mode)
  const selected = options.find(option => option.code === optionCode)
  const packageAddOns = configuration.options.find(option => option.category === 'package')?.configuration.add_ons ?? {}
  const baseRate = selected?.rates.find(rate => rate.material === (mode === 'package' ? null : material))?.amount ?? 0
  const displayTotal = baseRate * quantity + (mode === 'package' && selected ? addOns.reduce((total, code) => total + (selected.configuration.add_ons[code]?.amount ?? 0), 0) : 0)
  function toggle(code: PhotoAddOnCode) {
    setAddOns(current => current.includes(code) ? current.filter(item => item !== code) : [...current.filter(item => code === 'formal_attire' ? item !== 'toga' : code === 'toga' ? item !== 'formal_attire' : true), code])
  }
  function review() {
    if (inFlight.current || !saveState.needsSave) return
    if (!selected || !Number.isSafeInteger(quantity) || quantity < 1 || quantity > 2147483647 || (mode === 'loose_print' && !material) || (addOns.includes('with_name') && !name.trim())) { setMessage('Choose a current option, valid quantity and all required photo preferences.'); return }
    if (unified && configuration.file?.validation_status !== 'valid') return
    const request = { selection }
    if (unified?.start(request) === false) return
    setMessage('')
    inFlight.current = true
    const save = async () => {
      try {
        const result = await saveGuestPhotoPrintConfiguration(configuration.submission_id, { mode, optionCode, material: mode === 'loose_print' ? material : null, quantity, addOns: mode === 'package' ? addOns : [], nameToDisplay: mode === 'package' && addOns.includes('with_name') ? name : null })
        if (result.status === 'error') { setMessage(result.message); return }
        saveState.markSaved()
        if (unified) unified.saved(request)
        else router.push(`/guest/order/draft/${configuration.submission_id}/review`)
      } catch { setMessage('SwiftPress could not save this Photo Print configuration. Please try again.') } finally { inFlight.current = false; setInlinePending(false); unified?.finish(request) }
    }
    if (unified) { setInlinePending(true); void save() }
    else start(save)
  }
  return <form onSubmit={event => { event.preventDefault(); review() }}><fieldset disabled={pending} className="min-w-0 border-0 p-0"><section aria-labelledby="guest-photo-heading" className="mt-8 rounded-2xl border border-slate-200 bg-white p-4 shadow-md sm:p-7">
    <h2 id="guest-photo-heading" className="text-2xl font-bold text-[#19285f]">Photo Print Configuration</h2>
    <p className="mt-2 text-sm leading-6 text-slate-600">Choose Package or Loose Photo Print. Your uploaded photo stays attached when you switch modes.</p>
    <div role="tablist" aria-label="Photo Print mode" className="mt-5 grid grid-cols-2 overflow-hidden rounded-xl border border-slate-300 bg-slate-50 p-1">{([['package', 'Package'], ['loose_print', 'Loose Photo Print']] as const).map(([value, label]) => <button key={value} type="button" role="tab" aria-selected={mode === value} disabled={pending} onClick={() => { setMode(value); setOptionCode(''); setMaterial(value === 'loose_print' ? 'matte' : null); setAddOns([]); unified?.invalidate() }} className={`min-h-12 rounded-lg px-4 py-3 font-semibold outline-none transition focus-visible:ring-2 focus-visible:ring-[#315fdc] ${mode === value ? 'bg-[#4774f6] text-white shadow-sm' : 'text-slate-600 hover:bg-white hover:text-[#19285f]'}`}>{label}</button>)}</div>

    {mode === 'package' ? (
      <div className="mt-7 grid gap-6 lg:grid-cols-[minmax(0,1.55fr)_minmax(15rem,0.65fr)] lg:items-start">
        <fieldset disabled={pending} className="min-w-0">
          <legend className="text-lg font-bold text-[#19285f]">Select a package</legend>
          <div className="mt-4 grid gap-3">{options.map(option => {
            const rate = option.rates.find(item => item.material === null)
            return <label key={option.code} className={`flex min-h-24 cursor-pointer items-start gap-3 rounded-xl border bg-white p-4 transition focus-within:ring-2 focus-within:ring-[#315fdc] ${optionCode === option.code ? 'border-[#4774f6] bg-blue-50/40 shadow-sm' : 'border-slate-200 hover:border-slate-300'}`}><input type="radio" name="photo_option" checked={optionCode === option.code} onChange={() => setOptionCode(option.code)} className="mt-1 size-5 shrink-0" /><span className="min-w-0 flex-1"><span className="flex flex-wrap items-start justify-between gap-x-4 gap-y-1"><strong className="text-[#19285f]">{option.display_name}</strong>{showPricing ? <span className="shrink-0 font-semibold text-[#19285f]">{rate ? formatPhp(rate.amount) : ''}</span> : null}</span><span className="mt-1 block text-sm leading-6 text-slate-600">{option.description}</span></span></label>
          })}</div>
        </fieldset>
        <label className="block rounded-xl border border-slate-200 bg-slate-50 p-5 font-semibold text-[#19285f]">Number of sets<PositiveQuantityInput min={1} disabled={pending} value={quantity}  className="mt-3 min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4 text-slate-950 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]" onValueChange={value => { setQuantity(Number(value)) }} /></label>
      </div>
    ) : (
      <div className="mt-7 grid gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(15rem,0.8fr)] lg:items-start">
        <fieldset disabled={pending} className="min-w-0 rounded-xl border border-slate-200 bg-slate-50 p-5 sm:p-6"><legend className="sr-only">Photo option</legend><h3 className="text-lg font-bold text-[#19285f]">Select a photo size</h3><div className="mt-4 grid gap-3 sm:grid-cols-2">{options.map(option => {
          const rate = option.rates.find(item => item.material === material)
          return <label key={option.code} className={`flex min-h-24 cursor-pointer gap-3 rounded-xl border bg-white p-4 transition focus-within:ring-2 focus-within:ring-[#315fdc] ${optionCode === option.code ? 'border-[#4774f6] shadow-sm' : 'border-slate-200 hover:border-slate-300'}`}><input type="radio" name="photo_option" checked={optionCode === option.code} onChange={() => setOptionCode(option.code)} className="mt-1 size-5 shrink-0" /><span><strong className="block text-[#19285f]">{option.display_name}</strong><span className="mt-1 block text-sm text-slate-600">{option.description}</span>{showPricing ? <span className="mt-2 block text-sm font-semibold">{rate ? formatPhp(rate.amount) : ''}</span> : null}</span></label>
        })}</div></fieldset>
        <div className="space-y-5"><fieldset disabled={pending} className="rounded-xl border border-slate-200 bg-slate-50 p-5"><legend className="sr-only">Photo paper</legend><h3 className="text-lg font-bold text-[#19285f]">Photo paper</h3><div className="mt-3 grid gap-3">{([['glossy', 'Glossy Photo Paper'], ['matte', 'Matte Photo Paper']] as const).map(([value, label]) => <label key={value} className={`flex min-h-12 items-center gap-3 rounded-lg border bg-white px-4 focus-within:ring-2 focus-within:ring-[#315fdc] ${material === value ? 'border-[#4774f6]' : 'border-slate-200'}`}><input type="radio" name="photo_material" checked={material === value} onChange={() => setMaterial(value)} className="size-5" />{label}</label>)}</div></fieldset>
        <label className="block rounded-xl border border-slate-200 bg-slate-50 p-5 font-semibold text-[#19285f]">Pieces<PositiveQuantityInput min={1} disabled={pending} value={quantity}  className="mt-3 min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4 text-slate-950 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]" onValueChange={value => { setQuantity(Number(value)) }} /></label></div>
      </div>
    )}

    {mode === 'package' ? <fieldset disabled={pending} className="mt-7 rounded-xl border border-slate-200 bg-slate-50 p-5 sm:p-6"><legend className="px-1 text-lg font-bold text-[#19285f]">Optional editing add-ons</legend><p className="mt-1 text-sm leading-6 text-slate-600">Each selected add-on is charged once for this one uploaded photo, not per set. With Name can be combined with either Formal Attire or Toga; Formal Attire and Toga cannot be selected together. White Background is required and included.</p><div className="mt-4 grid gap-3">{(['with_name', 'formal_attire', 'toga'] as const).map(code => <label key={code} className="flex min-h-12 items-center justify-between gap-3 rounded-lg border border-slate-200 bg-white px-4 py-3 focus-within:ring-2 focus-within:ring-[#315fdc]"><span className="flex items-center gap-3"><input type="checkbox" checked={addOns.includes(code)} onChange={() => toggle(code)} className="size-5" />{guestDisplayLabel(code)}</span>{showPricing ? <span className="font-semibold">+{formatPhp(packageAddOns[code]?.amount ?? 0)}</span> : null}</label>)}</div>{addOns.includes('with_name') ? <label className="mt-4 block font-semibold text-[#19285f]">Name to Display<input disabled={pending} maxLength={120} value={name} onChange={event => setName(event.target.value)} className="mt-2 min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]" /><span className="mt-1 block text-xs font-normal text-slate-600">Capitalization will be kept exactly as entered.</span></label> : null}</fieldset> : null}
    {selected && !unified ? <div className="mt-6 rounded-xl border border-[#c9d3ed] bg-[#f7f8ff] p-5"><h3 className="font-bold text-[#19285f]">Price preview</h3><p className="mt-2 text-sm text-slate-600">Display only. SwiftPress recalculates from protected database rates before Review.</p><div className="mt-3 flex items-center justify-between gap-4 text-lg font-bold text-[#19285f]"><span>Estimated total</span><span className="shrink-0">{formatPhp(displayTotal)}</span></div>{mode === 'package' && selected.included_quantity ? <p className="mt-2 text-sm">Total physical output: <strong>{selected.included_quantity * quantity} pieces</strong></p> : null}</div> : null}
    {message ? <p role="alert" className="mt-3 rounded-lg border border-red-300 bg-red-50 p-3 text-center text-sm text-red-950">{message}</p> : null}
  </section><div className="mx-auto mt-6 w-full sm:w-[70%]"><button hidden={!!unified && !message} type="button" onClick={review} disabled={pending || !saveState.needsSave || !optionCode || configuration.file?.validation_status !== 'valid'} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:opacity-60">{pending ? 'Preparing Review…' : (unified ? 'Update Itemized Cost' : 'Review Photo Print Order')}</button></div></fieldset></form>
}
