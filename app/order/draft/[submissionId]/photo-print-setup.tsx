'use client'

import { useState, useTransition } from 'react'
import { useRouter } from 'next/navigation'

import { formatPhp } from '../../../../lib/order/registered-customer-book-binding-cost'
import { photoAddOnLabel, type PhotoAddOnCode, type PhotoConfiguration, type PhotoMaterial, type PhotoMode } from '../../../../lib/order/registered-customer-photo-print'
import { savePhotoConfiguration } from './photo-actions'

export function PhotoPrintSetup({ configuration }: { configuration: PhotoConfiguration }) {
  const router = useRouter()
  const initialOption = configuration.options.find((option) => option.code === configuration.selected_option_code)
  const [mode, setMode] = useState<PhotoMode>(initialOption?.category ?? 'package')
  const [optionCode, setOptionCode] = useState(initialOption?.code ?? '')
  const [material, setMaterial] = useState<PhotoMaterial | null>(configuration.selected_material)
  const [quantity, setQuantity] = useState(configuration.quantity)
  const [addOns, setAddOns] = useState<PhotoAddOnCode[]>(configuration.selected_add_ons)
  const [nameToDisplay, setNameToDisplay] = useState(configuration.name_to_display ?? '')
  const [message, setMessage] = useState('')
  const [pending, startTransition] = useTransition()

  const options = configuration.options.filter((option) => option.category === mode)
  const selected = options.find((option) => option.code === optionCode)
  const authoritativePackageAddOns = configuration.options.find((option) => option.category === 'package')?.configuration.add_ons ?? {}
  const displayedBaseRate = selected?.rates.find((rate) => rate.material === (mode === 'package' ? null : material))?.amount
  const addOnTotal = mode === 'package' && selected
    ? addOns.reduce((total, code) => total + (selected.configuration.add_ons[code]?.amount ?? 0), 0)
    : 0
  const displayTotal = (displayedBaseRate ?? 0) * quantity + addOnTotal

  function changeMode(nextMode: PhotoMode) {
    setMode(nextMode)
    setOptionCode('')
    setQuantity(1)
    setMaterial(null)
    setAddOns([])
    setNameToDisplay('')
    setMessage('Your uploaded photo is kept. Choose the options for this mode.')
  }

  function toggleAddOn(code: PhotoAddOnCode) {
    setAddOns((current) => {
      if (current.includes(code)) return current.filter((item) => item !== code)
      if (code === 'formal_attire') return [...current.filter((item) => item !== 'toga'), code]
      if (code === 'toga') return [...current.filter((item) => item !== 'formal_attire'), code]
      return [...current, code]
    })
    if (code === 'with_name' && addOns.includes(code)) setNameToDisplay('')
  }

  function review() {
    if (!selected || quantity < 1 || !Number.isSafeInteger(quantity)) {
      setMessage('Choose an option and enter a quantity of at least 1.')
      return
    }
    if (mode === 'loose_print' && !material) {
      setMessage('Choose either Glossy or Matte Photo Paper.')
      return
    }
    if (addOns.includes('with_name') && !nameToDisplay.trim()) {
      setMessage('Enter the Name to Display exactly as it should be printed.')
      return
    }
    startTransition(async () => {
      setMessage('Calculating the authoritative Photo Print price…')
      try {
        const result = await savePhotoConfiguration(configuration.submission_id, {
          mode, optionCode: selected.code, material: mode === 'loose_print' ? material : null,
          quantity, addOns: mode === 'package' ? addOns : [],
          nameToDisplay: mode === 'package' && addOns.includes('with_name') ? nameToDisplay : null,
        })
        if (result.status === 'error') {
          setMessage(result.message)
          return
        }
        router.push(result.reviewPath)
      } catch {
        setMessage('SwiftPress could not save this Photo Print configuration. Please try again.')
      }
    })
  }

  return (
    <section aria-labelledby="photo-configuration-heading" className="mt-9 border-t border-slate-200 pt-8">
      <h2 id="photo-configuration-heading" className="text-2xl font-bold text-[#19285f]">Photo Print configuration</h2>
      <p className="mt-2 text-sm leading-6 text-slate-600">Choose Package or Loose Photo Print. Your uploaded photo stays attached when you switch modes.</p>

      <div role="tablist" aria-label="Photo Print mode" className="mt-5 grid grid-cols-2 border-b border-slate-300">
        {([['package', 'Package'], ['loose_print', 'Loose Photo Print']] as const).map(([value, label]) => (
          <button key={value} type="button" role="tab" aria-selected={mode === value} onClick={() => changeMode(value)}
            className={`min-h-12 border-b-2 px-4 py-3 font-semibold outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc] ${mode === value ? 'border-[#19285f] text-[#19285f]' : 'border-transparent text-slate-500'}`}>
            {label}
          </button>
        ))}
      </div>

      <div className="mt-6 grid gap-6 lg:grid-cols-[1fr_0.8fr]">
        <fieldset className="rounded-xl bg-[#edf0ff] p-5 sm:p-6">
          <legend className="sr-only">{mode === 'package' ? 'Select a complete package' : 'Select a photo size'}</legend>
          <h3 aria-hidden="true" className="text-lg font-bold text-[#19285f]">{mode === 'package' ? 'Select a complete package' : 'Select a photo size'}</h3>
          <div className="mt-3 grid gap-3 sm:grid-cols-2">
            {options.map((option) => {
              const rate = option.rates.find((item) => item.material === (mode === 'package' ? null : material))
              return <label key={option.code} className={`flex min-h-24 cursor-pointer gap-3 rounded-xl border bg-white p-4 outline-none transition focus-within:ring-2 focus-within:ring-[#315fdc] ${optionCode === option.code ? 'border-[#315fdc] shadow-sm' : 'border-transparent'}`}>
                <input type="radio" name="photo_option" value={option.code} checked={optionCode === option.code} onChange={() => setOptionCode(option.code)} className="mt-1 size-5" />
                <span><span className="block font-bold text-[#19285f]">{option.display_name}</span><span className="mt-1 block text-sm text-slate-600">{option.description}</span><span className="mt-2 block text-sm font-semibold text-slate-900">{rate ? formatPhp(rate.amount) : mode === 'loose_print' ? 'Choose material for price' : ''}</span></span>
              </label>
            })}
          </div>
        </fieldset>

        <div className="space-y-5">
          {mode === 'loose_print' ? <fieldset className="rounded-xl bg-[#edf0ff] p-5">
            <legend className="sr-only">Photo paper</legend>
            <h3 aria-hidden="true" className="text-lg font-bold text-[#19285f]">Photo paper</h3>
            <div className="mt-3 grid gap-3">
              {([['glossy', 'Glossy Photo Paper'], ['matte', 'Matte Photo Paper']] as const).map(([value, label]) => <label key={value} className={`flex min-h-12 items-center gap-3 rounded-lg border bg-white px-4 ${material === value ? 'border-[#315fdc]' : 'border-transparent'}`}><input type="radio" name="photo_material" checked={material === value} onChange={() => setMaterial(value)} className="size-5" />{label}</label>)}
            </div>
          </fieldset> : null}

          <label className="block rounded-xl bg-[#edf0ff] p-5 font-semibold text-[#19285f]">
            {mode === 'package' ? 'Complete sets' : 'Pieces'}
            <input type="number" min={1} step={1} value={quantity} onChange={(event) => setQuantity(Number(event.target.value))} className="mt-2 min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4 text-slate-950" />
          </label>
        </div>
      </div>

      {mode === 'package' ? <fieldset className="mt-6 rounded-xl bg-[#edf0ff] p-5 sm:p-6">
        <legend className="px-1 text-lg font-bold text-[#19285f]">Optional editing add-ons</legend>
        <p className="mt-1 text-sm text-slate-600">Each selected add-on is charged once for this one uploaded photo, not per set. With Name can be combined with either Formal Attire or Toga; Formal Attire and Toga cannot be selected together.</p>
        <div className="mt-4 grid gap-3">
          {(['with_name', 'formal_attire', 'toga'] as const).map((code) => <label key={code} className="flex min-h-12 items-center justify-between gap-3 rounded-lg bg-white px-4 py-3"><span className="flex items-center gap-3"><input type="checkbox" checked={addOns.includes(code)} onChange={() => toggleAddOn(code)} className="size-5" />{photoAddOnLabel(code)}</span><span className="font-semibold">+{formatPhp(authoritativePackageAddOns[code]?.amount ?? 0)}</span></label>)}
        </div>
        {addOns.includes('with_name') ? <label className="mt-4 block font-semibold text-[#19285f]">Name to Display<input value={nameToDisplay} maxLength={120} required onChange={(event) => setNameToDisplay(event.target.value)} className="mt-2 min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4 text-slate-950" /><span className="mt-1 block text-xs font-normal text-slate-600">Capitalization will be kept exactly as entered.</span></label> : null}
      </fieldset> : null}

      {selected ? <div className="mt-6 rounded-xl border border-slate-200 p-5">
        <h3 className="font-bold text-[#19285f]">Price preview</h3>
        <p className="mt-2 text-sm text-slate-600">Display only. SwiftPress recalculates from protected database rates before Review.</p>
        <div className="mt-3 flex items-center justify-between text-lg font-bold"><span>Estimated total</span><span>{formatPhp(displayTotal)}</span></div>
        {mode === 'package' && selected.included_quantity ? <p className="mt-2 text-sm">Total physical output: <strong>{selected.included_quantity * quantity} pieces</strong></p> : null}
      </div> : null}

      <button type="button" onClick={review} disabled={pending || configuration.file?.validation_status !== 'valid'} className="mt-7 flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white outline-none hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">{pending ? 'Preparing Review…' : 'Review Photo Print Order'}</button>
      {configuration.file?.validation_status !== 'valid' ? <p className="mt-3 text-center text-sm text-slate-600">Upload one photo and wait for validation before reviewing.</p> : null}
      {message ? <p role="status" className="mt-3 rounded-lg bg-blue-50 p-3 text-center text-sm text-blue-950">{message}</p> : null}
    </section>
  )
}
