'use client'

import { unifiedPhotoSelectionKey } from '../../lib/order/unified-order-state'

import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { useUnifiedOrder } from './unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'

import { useEffect, useLayoutEffect, useRef, useState, useTransition } from 'react'
import { useRouter } from '@/web/nav'
import { StatusNotice, type StatusNoticeTone } from '@/components/ui/status-notice'
import { OrderProcessingStatus } from '@/components/order/order-processing-status'

import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
import { photoAddOnLabel, type PhotoAddOnCode, type PhotoConfiguration, type PhotoMaterial, type PhotoMode } from '../../lib/order/registered-customer-photo-print'
import type { SavePhotoConfigurationInput, SavePhotoConfigurationResult } from '../../app/order/draft/[submissionId]/photo-actions'

export function PhotoPreferencesForm({ autoQuote = false, configuration, showPricing, saveAction, onSaved, onDirty, onPendingChange }: {
  configuration: PhotoConfiguration; showPricing: boolean
  autoQuote?: boolean
  saveAction: (id: string, input: SavePhotoConfigurationInput) => Promise<SavePhotoConfigurationResult>
  onSaved?: () => Promise<void>; onDirty?: () => void; onPendingChange?: (pending: boolean) => void
}) {
  const router = useRouter()
  const unified = useUnifiedOrder()
  const inFlight = useRef(false)
  const initialOption = configuration.options.find((option) => option.code === configuration.selected_option_code)
  const [mode, setMode] = useState<PhotoMode>(initialOption?.category ?? 'package')
  const [optionCode, setOptionCode] = useState(initialOption?.code ?? '')
  const [material, setMaterial] = useState<PhotoMaterial | null>(configuration.selected_material ?? (initialOption?.category === 'loose_print' ? 'matte' : null))
  const [quantity, setQuantity] = useState(Number(initialQuantity(configuration.quantity)))
  const [addOns, setAddOns] = useState<PhotoAddOnCode[]>(configuration.selected_add_ons)
  const [nameToDisplay, setNameToDisplay] = useState(configuration.name_to_display ?? '')
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<StatusNoticeTone>('info')
  const [transitionPending, startTransition] = useTransition()
  const [inlinePending, setInlinePending] = useState(false)
  const pending = transitionPending || inlinePending

  const options = configuration.options.filter((option) => option.category === mode)
  const selected = options.find((option) => option.code === optionCode)
  const authoritativePackageAddOns = configuration.options.find((option) => option.category === 'package')?.configuration.add_ons ?? {}
  const displayedBaseRate = selected?.rates.find((rate) => rate.material === (mode === 'package' ? null : material))?.amount
  const addOnTotal = mode === 'package' && selected
    ? addOns.reduce((total, code) => total + (selected.configuration.add_ons[code]?.amount ?? 0), 0)
    : 0
  const displayTotal = (displayedBaseRate ?? 0) * quantity + addOnTotal

  const selection = unifiedPhotoSelectionKey({ submissionId: configuration.submission_id, fileId: configuration.file?.id ?? null,
    mode, optionCode, material, quantity, addOns: mode === 'package' ? addOns : [], nameToDisplay })
  // File readiness changes independently. A foreign preference edit must not
  // silently replace the revision against which the displayed edits began.
  const preferenceKey = unifiedPhotoSelectionKey({ submissionId: configuration.submission_id, fileId: null,
    mode, optionCode, material, quantity, addOns: mode === 'package' ? addOns : [], nameToDisplay })
  const serverPreferenceKey = initialOption ? unifiedPhotoSelectionKey({ submissionId: configuration.submission_id, fileId: null,
    mode: initialOption.category, optionCode: initialOption.code,
    material: configuration.selected_material ?? (initialOption.category === 'loose_print' ? 'matte' : null),
    quantity: configuration.quantity, addOns: configuration.selected_add_ons, nameToDisplay: configuration.name_to_display ?? '' }) : null
  const expectedRevision = useRef(configuration.preferences_revision)
  useLayoutEffect(() => {
    if (serverPreferenceKey === preferenceKey) expectedRevision.current = configuration.preferences_revision
  }, [configuration.preferences_revision, serverPreferenceKey, preferenceKey])
  const saveState = useConfigurationSave(configuration.submission_id, selection,
    initialOption ? unifiedPhotoSelectionKey({ submissionId: configuration.submission_id, fileId: configuration.file?.id ?? null,
      mode: initialOption.category, optionCode: initialOption.code, material: configuration.selected_material ?? (initialOption.category === 'loose_print' ? 'matte' : null),
      quantity: configuration.quantity, addOns: configuration.selected_add_ons, nameToDisplay: configuration.name_to_display ?? '' }) : null,
    { initiallySaved: configuration.photo_preferences_version === 1 ? !!initialOption : undefined, confirmedCurrent: unified?.current, invalidate: unified?.current ? unified.invalidate : undefined, reconcile: unified && !unified.current && !unified.frozen ? unified.recheck : undefined })
  const photoChanged = unified?.photoChanged
  useEffect(() => { photoChanged?.(selection) }, [photoChanged, selection])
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
    setNameToDisplay(configuration.name_to_display ?? '')
  }

  function changeMode(nextMode: PhotoMode) {
    setMode(nextMode)
    setOptionCode('')
    setQuantity(1)
    setMaterial(nextMode === 'loose_print' ? 'matte' : null)
    unified?.invalidate()
    setAddOns([])
    setNameToDisplay('')
    setMessage('')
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
    if (inFlight.current || pending || !saveState.needsSave) return
    if (configuration.photo_preferences_version !== 1 && configuration.file?.validation_status !== 'valid') return
    if (!selected || quantity < 1 || !Number.isSafeInteger(quantity)) {
      setMessageTone('error')
      setMessage('Choose an option and enter a quantity of at least 1.')
      return
    }
    if (mode === 'loose_print' && !material) {
      setMessageTone('error')
      setMessage('Choose either Glossy or Matte Photo Paper.')
      return
    }
    if (addOns.includes('with_name') && !nameToDisplay.trim()) {
      setMessageTone('error')
      setMessage('Enter the Name to Display exactly as it should be printed.')
      return
    }
    const request = { selection }
    if (unified?.start(request) === false) return
    inFlight.current = true
    onPendingChange?.(true)
    const save = async () => {
      setMessageTone('info')
      setMessage('Saving preferences...')
      try {
        const result = await saveAction(configuration.submission_id, {
          expectedRevision: expectedRevision.current, mode, optionCode: selected.code, material: mode === 'loose_print' ? material : null,
          quantity, addOns: mode === 'package' ? addOns : [],
          nameToDisplay: mode === 'package' && addOns.includes('with_name') ? nameToDisplay : null,
        })
        if (result.status === 'error') {
          setMessageTone('error')
          setMessage(result.message)
          return
        }
        saveState.markSaved()
        setMessage('')
        if (onSaved) await onSaved()
        if (unified) unified.saved(request)
        else if (!onSaved) router.push(result.reviewPath)
      } catch {
        setMessageTone('error')
        setMessage('SwiftPress could not save this Photo Print configuration. Please try again.')
      } finally { inFlight.current = false; setInlinePending(false); unified?.finish(request); onPendingChange?.(false) }
    }
    if (unified) { setInlinePending(true); void save() }
    else startTransition(save)
  }

  // Only a customer-selected option may trigger photo pricing. Never pick a package.
  const attempted = useRef<string | null>(null)
  const latestReview = useRef(review)
  useLayoutEffect(() => { latestReview.current = review })
  const automatic = autoQuote && !!unified?.deferWhileRefreshing
  const canQuote = automatic && (configuration.photo_preferences_version === 1 || configuration.file?.validation_status === 'valid') &&
    !!selected && Number.isSafeInteger(quantity) && quantity > 0 &&
    (mode !== 'loose_print' || !!material) && (!addOns.includes('with_name') || !!nameToDisplay.trim())
  useEffect(() => {
    if (!canQuote || !saveState.needsSave) { attempted.current = null; return }
    if (pending || unified?.frozen || attempted.current === selection) return
    const timer = setTimeout(() => {
      attempted.current = selection
      latestReview.current()
    }, 450)
    return () => clearTimeout(timer)
  }, [canQuote, saveState.needsSave, pending, unified?.frozen, selection])

  return (
    <form onChange={() => { setMessage(''); onDirty?.() }} onSubmit={event => { event.preventDefault(); review() }}>
    <fieldset disabled={pending} className="min-w-0 border-0 p-0">
    <section aria-labelledby="photo-configuration-heading" className="mt-4 rounded-lg border border-slate-200 bg-white p-4 shadow-sm sm:p-6">
      <h2 id="photo-configuration-heading" className="text-2xl font-bold tracking-tight text-[#19285f]">Photo Print Configuration</h2>
      <p className="mt-2 text-sm leading-6 text-slate-600">Choose a package or customize individual photo prints.</p>

      <div role="tablist" aria-label="Photo Print mode" className="mt-5 grid grid-cols-2 gap-1 rounded-lg border border-slate-200 bg-slate-100 p-1">
        {([['package', 'Package'], ['loose_print', 'Loose Photo Print']] as const).map(([value, label]) => (
          <button key={value} type="button" role="tab" aria-selected={mode === value} onClick={() => changeMode(value)}
            className={`min-h-11 rounded-md border px-3 py-2.5 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 ${mode === value ? 'border-slate-200 bg-white text-[#19285f] shadow-sm' : 'border-transparent text-slate-600 hover:bg-white/70 hover:text-[#19285f]'}`}>
            {label}
          </button>
        ))}
      </div>

      <div className="mt-6 grid items-start gap-5 lg:grid-cols-[minmax(0,1fr)_15rem]">
        <fieldset className="min-w-0 rounded-lg border border-slate-200 bg-slate-50 p-4 sm:p-5">
          <legend className="sr-only">{mode === 'package' ? 'Select a package' : 'Select a photo size'}</legend>
          <h3 aria-hidden="true" className="text-lg font-bold text-[#19285f]">{mode === 'package' ? 'Select a package' : 'Select a photo size'}</h3>
          <div className="mt-4 grid gap-3">
            {options.map((option) => {
              const rate = option.rates.find((item) => item.material === (mode === 'package' ? null : material))
              return <label key={option.code} className={`flex min-h-20 cursor-pointer items-start gap-3 rounded-lg border bg-white p-4 outline-none transition-colors focus-within:ring-2 focus-within:ring-[#315fdc] focus-within:ring-offset-2 ${optionCode === option.code ? 'border-[#315fdc] bg-blue-50/40' : 'border-slate-200 hover:border-blue-300'}`}>
                <input type="radio" name="photo_option" value={option.code} checked={optionCode === option.code} onChange={() => setOptionCode(option.code)} className="mt-1 size-5 shrink-0 accent-[#315fdc]" />
                <span className="min-w-0 flex-1 break-words">
                  <span className="block font-bold text-[#19285f]">{option.display_name}</span>
                  <span className="mt-1 block text-sm leading-5 text-slate-600">{option.description}</span>
                </span>
                {showPricing ? <span className="shrink-0 pl-2 text-right text-sm font-semibold text-slate-900">{rate ? formatPhp(rate.amount) : ''}</span> : null}
              </label>
            })}
          </div>
        </fieldset>

        <div className="min-w-0 space-y-4">
          {mode === 'loose_print' ? <fieldset className="rounded-lg border border-slate-200 bg-slate-50 p-4">
            <legend className="sr-only">Photo paper</legend>
            <h3 aria-hidden="true" className="text-lg font-bold text-[#19285f]">Photo paper</h3>
            <div className="mt-3 grid gap-3">
              {([['glossy', 'Glossy Photo Paper'], ['matte', 'Matte Photo Paper']] as const).map(([value, label]) => <label key={value} className={`flex min-h-12 cursor-pointer items-center gap-3 rounded-lg border bg-white px-4 py-2.5 text-sm font-medium outline-none transition-colors focus-within:ring-2 focus-within:ring-[#315fdc] focus-within:ring-offset-2 ${material === value ? 'border-[#315fdc] bg-blue-50/40 text-[#19285f]' : 'border-slate-200 hover:border-blue-300'}`}><input type="radio" name="photo_material" checked={material === value} onChange={() => setMaterial(value)} className="size-5 shrink-0 accent-[#315fdc]" />{label}</label>)}
            </div>
          </fieldset> : null}

          <label className="block rounded-lg border border-slate-200 bg-slate-50 p-4 font-semibold text-[#19285f]">
            {mode === 'package' ? 'Number of sets' : 'Pieces'}
            <PositiveQuantityInput min={1} value={quantity}  className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-slate-950 outline-none focus:border-[#315fdc] focus:ring-2 focus:ring-[#315fdc]/20" onValueChange={value => { setQuantity(Number(value)) }} />
          </label>
        </div>
      </div>

      {mode === 'package' ? <fieldset className="mt-6 rounded-lg border border-slate-200 bg-slate-50 p-4 sm:p-5">
        <legend className="sr-only">Optional editing add-ons</legend>
        <h3 aria-hidden="true" className="text-lg font-bold text-[#19285f]">Optional editing add-ons</h3>
        <div className="mt-4 grid gap-3">
          {(['with_name', 'formal_attire', 'toga'] as const).map((code) => <label key={code} className={`flex min-h-12 cursor-pointer items-center justify-between gap-3 rounded-lg border bg-white px-4 py-3 outline-none transition-colors focus-within:ring-2 focus-within:ring-[#315fdc] focus-within:ring-offset-2 ${addOns.includes(code) ? 'border-[#315fdc] bg-blue-50/40' : 'border-slate-200 hover:border-blue-300'}`}><span className="flex min-w-0 items-center gap-3"><input type="checkbox" checked={addOns.includes(code)} onChange={() => toggleAddOn(code)} className="size-5 shrink-0 accent-[#315fdc]" /><span className="font-medium text-slate-900">{photoAddOnLabel(code)}</span></span>{showPricing ? <span className="shrink-0 font-semibold text-[#19285f]">+{formatPhp(authoritativePackageAddOns[code]?.amount ?? 0)}</span> : null}</label>)}
        </div>
        {addOns.includes('with_name') ? <label className="mt-4 block font-semibold text-[#19285f]">Name to Display<input value={nameToDisplay} maxLength={120} required onChange={(event) => setNameToDisplay(event.target.value)} className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-slate-950 outline-none focus:border-[#315fdc] focus:ring-2 focus:ring-[#315fdc]/20" /><span className="mt-1 block text-xs font-normal text-slate-600">Capitalization will be kept exactly as entered.</span></label> : null}
      </fieldset> : null}

      {selected && !unified && !onSaved ? <div className="mt-6 rounded-lg border border-slate-200 bg-white px-4 py-3 sm:px-5">
        <h3 className="font-bold text-[#19285f]">Price preview</h3>
        <div className="mt-2 flex items-center justify-between gap-4 text-lg font-bold"><span>Estimated total</span><span>{formatPhp(displayTotal)}</span></div>
        {mode === 'package' && selected.included_quantity ? <p className="mt-1 text-sm font-semibold text-slate-700">{selected.included_quantity * quantity} pieces</p> : null}
      </div> : null}

    </section>

    <div className="mx-auto mt-4 w-full max-w-xl">
      {(!automatic || !!message) && <button type="submit" disabled={pending || !saveState.needsSave || !optionCode || (configuration.photo_preferences_version !== 1 && configuration.file?.validation_status !== 'valid')} className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 font-semibold text-white outline-none transition-colors hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">{pending ? 'Saving...' : automatic ? 'Retry' : 'Save'}</button>}
      {message && (!unified || messageTone === 'error' || pending) ? pending && messageTone === 'info' ? <OrderProcessingStatus className="mt-3 justify-center" label="Saving preferences" /> : <StatusNotice tone={messageTone} role={messageTone === 'info' ? 'status' : undefined} className="mt-3 text-center">{message}</StatusNotice> : null}
    </div>
    </fieldset>
    </form>
  )
}
