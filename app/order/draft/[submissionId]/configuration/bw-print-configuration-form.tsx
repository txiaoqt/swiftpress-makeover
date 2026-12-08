'use client'

import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { printSelection } from '@/lib/order/configuration-save'
import { useUnifiedOrder } from '../../../../../components/order/unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'

import { FinishingSelection } from '@/components/order/finishing-selection'
import { isPhysicalFinishing } from '@/lib/order/finishing-semantics'

import { useRef, useState, type FormEvent } from 'react'
import { useRouter } from 'next/navigation'
import { StatusNotice, type StatusNoticeTone } from '@/components/ui/status-notice'
import { OrderProcessingStatus } from '@/components/order/order-processing-status'
import {
  type BwFinishingCode,
  type BwPaperSize,
  type BwPrintConfiguration,
} from '../../../../../lib/order/registered-customer-bw-print'
import { postgresIntegerMaximum } from '../../../../../lib/order/registered-customer-book-binding-configuration'
import { saveRegisteredCustomerBwPrintConfiguration } from './actions'
import { saveRegisteredCustomerColoredPrintConfiguration } from './actions'
import {
  isValidColoredStockSize,
  type ColoredPaperSize,
  type ColoredPaperStock,
  type ColoredPrintConfiguration,
} from '../../../../../lib/order/registered-customer-colored-print'

const paperSizes: Array<{ value: BwPaperSize; label: string }> = [
  { value: 'short', label: 'Short' }, { value: 'a4', label: 'A4' }, { value: 'long', label: 'Long' },
]
const coloredPaperSizes: Array<{ value: ColoredPaperSize; label: string }> = [
  { value: 'short', label: 'Short' }, { value: 'a4', label: 'A4' },
  { value: 'long', label: 'Long' }, { value: 'a5', label: 'A5' },
]
const optionalPaperStocks: Array<{ value: ColoredPaperStock; label: string }> = [
  { value: 'c2s_glossy_120', label: 'C2S Glossy — 120 gsm' },
  { value: 'c2s_glossy_150', label: 'C2S Glossy — 150 gsm' },
  { value: 'c2s_matte_150', label: 'C2S Matte — 150 gsm' },
]

export function BwPrintConfigurationForm({ initialConfiguration, blankPageKeys, printablePageKeys }: { initialConfiguration: BwPrintConfiguration | ColoredPrintConfiguration; blankPageKeys: string[]; printablePageKeys: string[] }) {
  const router = useRouter()
  const unified = useUnifiedOrder()
  const isColored = initialConfiguration.service_code === 'colored_print'
  const inFlight = useRef(false)
  const [paperSize, setPaperSize] = useState<BwPaperSize | ColoredPaperSize | null>(unified?.preferences.paperSize ?? initialConfiguration.paper_size)
  const [paperStock, setPaperStock] = useState<ColoredPaperStock | null>(
    unified?.preferences.paperStock !== undefined ? unified.preferences.paperStock : 'paper_stock' in initialConfiguration ? initialConfiguration.paper_stock : null,
  )
  const [copies, setCopies] = useState(unified?.preferences.copies ?? initialQuantity(initialConfiguration.quantity))
  const [finishing, setFinishing] = useState<BwFinishingCode>(initialConfiguration.finishing_items[0]?.finishing_code ?? 'none')
  const [folderQuantity, setFolderQuantity] = useState(String(initialConfiguration.finishing_items.find((item) => (item.finishing_code === 'folder' || isPhysicalFinishing(item.finishing_code)))?.quantity ?? 1))
  const blankPages = new Set(blankPageKeys)
  const printablePages = new Set(printablePageKeys)
  const [lamination, setLamination] = useState<Record<string, number>>(() => Object.fromEntries(initialConfiguration.finishing_items.filter((item) => item.finishing_code === 'lamination' && item.target_file_id && item.target_page_number && printablePages.has(`${item.target_file_id}:${item.target_page_number}`)).map((item) => [`${item.target_file_id}:${item.target_page_number}`, item.quantity])))
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<StatusNoticeTone>('info')
  const [saving, setSaving] = useState(false)
  const savedFinishing = initialConfiguration.finishing_items[0]?.finishing_code ?? 'none'
  const saveState = useConfigurationSave(JSON.stringify([initialConfiguration.submission_id, initialConfiguration.files, printablePageKeys]),
    printSelection(paperSize, isColored ? paperStock : null, copies, finishing, folderQuantity, lamination),
    printSelection(initialConfiguration.paper_size, 'paper_stock' in initialConfiguration ? initialConfiguration.paper_stock : null,
      initialConfiguration.quantity, savedFinishing, initialConfiguration.finishing_items[0]?.quantity ?? 1,
      Object.fromEntries(initialConfiguration.finishing_items.filter(item => item.finishing_code === 'lamination').map(item => [`${item.target_file_id}:${item.target_page_number}`, item.quantity]))),
    { confirmedCurrent: unified?.current, invalidate: unified?.current ? unified.invalidate : undefined, reconcile: unified && !unified.current && !unified.frozen ? unified.recheck : undefined })


  function changeCopies(delta: number) {
    const current = Number(copies)
    updateCopies(Number.isSafeInteger(current) ? Math.min(postgresIntegerMaximum, Math.max(1, current + delta)) : 1)
  }

  function updateCopies(next: number) {
    if (!Number.isSafeInteger(next) || next < 1 || next > postgresIntegerMaximum) return
    setCopies(String(next))
    unified?.stage?.({ copies: String(next) })
    setLamination((current) => Object.fromEntries(Object.entries(current).map(([key, quantity]) => [key, Math.min(quantity, next)])))
  }

  function typeCopies(value: string) {
    if (!/^[1-9][0-9]*$/.test(value)) return
    updateCopies(Number(value))
  }

  function typeLaminationQuantity(key: string, value: string) {
    if (!/^[1-9][0-9]*$/.test(value)) return
    const quantity = Number(value)
    if (!Number.isSafeInteger(quantity) || quantity > Number(copies)) return
    setLamination((current) => ({ ...current, [key]: quantity }))
  }


  function changeLaminationQuantity(key: string, delta: number) {
    const copyCount = Number(copies)
    const maximum = Number.isSafeInteger(copyCount) && copyCount >= 1
      ? Math.min(copyCount, postgresIntegerMaximum)
      : 1
    setLamination((current) => ({
      ...current,
      [key]: Math.min(maximum, Math.max(1, (current[key] ?? 1) + delta)),
    }))
  }

  function changePaperStock(nextStock: ColoredPaperStock | null) {
    const nextSize = paperSize && isValidColoredStockSize(nextStock, paperSize as ColoredPaperSize) ? paperSize : nextStock === null ? 'short' : 'a4'
    setPaperStock(nextStock)
    setPaperSize(nextSize)
    unified?.stage?.({ paperStock: nextStock, paperSize: nextSize })
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (inFlight.current || !saveState.needsSave) return
    if (initialConfiguration.finishing_availability !== null && finishing === 'folder') {
      setMessageTone('error'); setMessage('Choose Short or Long for Folder before continuing.'); return
    }
    unified?.start()
    inFlight.current = true; setSaving(true); setMessageTone('info'); setMessage('Saving…')
    const targets = Object.entries(lamination).filter(([, quantity]) => quantity > 0).map(([key, quantity]) => {
      const [fileId, page] = key.split(':')
      return { file_id: fileId, page_number: Number(page), quantity }
    })
    try {
      const save = initialConfiguration.service_code === 'colored_print'
        ? saveRegisteredCustomerColoredPrintConfiguration
        : saveRegisteredCustomerBwPrintConfiguration
      const result = await save(initialConfiguration.submission_id, {
        paper_size: paperSize, quantity: copies, finishing_code: finishing,
        paper_stock: isColored ? paperStock : null,
        folder_quantity: (finishing === 'folder' || isPhysicalFinishing(finishing)) ? folderQuantity : null,
        lamination_targets: finishing === 'lamination' ? targets : [],
      })
      if (result.status === 'error') { setMessageTone('error'); setMessage(result.message); return }
      saveState.markSaved()
      setMessage('')
      if (unified) unified.saved()
      else router.push(result.reviewPath)
    } catch { setMessageTone('error'); setMessage('Preferences could not be saved. Please try again.') }
    finally { inFlight.current = false; setSaving(false); unified?.finish() }
  }

  return <form onSubmit={submit} noValidate>
    <section aria-labelledby="print-preferences-heading" className="mt-8 min-w-0 rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
      <h2 id="print-preferences-heading" className={unified ? 'sr-only' : 'text-2xl font-bold text-[#19285f]'}>Print Preferences</h2>
      <fieldset disabled={saving} className={unified ? 'grid gap-6 sm:grid-cols-2' : 'mt-5 space-y-6'}>
        <fieldset>
          <legend className="text-sm font-semibold text-slate-900">Paper Size</legend>
          <div className={`mt-3 grid min-w-0 gap-2 ${isColored ? 'grid-cols-2 sm:grid-cols-4' : 'grid-cols-3'}`}>
            {(isColored ? coloredPaperSizes : paperSizes).map((option) => {
              const disabled = isColored && !isValidColoredStockSize(paperStock, option.value as ColoredPaperSize)
              return <label key={option.value} className={`min-w-0 ${disabled ? 'cursor-not-allowed' : 'cursor-pointer'}`}>
                <input className="peer sr-only" type="radio" name="paper_size" disabled={disabled} checked={paperSize === option.value} onChange={() => { setPaperSize(option.value); unified?.stage?.({ paperSize: option.value, ...(isColored ? { paperStock } : {}) }) }} />
                <span className="flex min-h-11 items-center justify-center rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-slate-900 outline-none transition-colors peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc] peer-focus-visible:ring-offset-2 peer-disabled:border-slate-200 peer-disabled:bg-slate-100 peer-disabled:text-slate-400">{option.label}</span>
              </label>
            })}
          </div>
          <p className="mt-2 text-xs text-slate-600">Unavailable sizes are disabled for the selected paper.</p>
        </fieldset>

        {isColored ? <fieldset className={unified ? 'order-2 sm:col-span-2' : undefined}>
          <legend className="text-sm font-semibold text-slate-900">Optional Paper</legend>
          <p className="mt-1 text-sm text-slate-600">Leave unselected to use standard bond paper.</p>
          <div className="mt-3 grid gap-2 sm:grid-cols-3">{optionalPaperStocks.map((stock) => <button key={stock.value} type="button" aria-pressed={paperStock === stock.value} onClick={() => changePaperStock(paperStock === stock.value ? null : stock.value)} className={`min-h-11 rounded-lg border px-3 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 ${paperStock === stock.value ? 'border-[#315fdc] bg-[#315fdc] text-white' : 'border-slate-300 bg-white text-slate-900 hover:border-[#315fdc]'}`}>{stock.label}</button>)}</div>
          {paperStock ? <button type="button" onClick={() => changePaperStock(null)} className="mt-2 rounded px-2 py-1 text-sm font-semibold text-[#315fdc] outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#315fdc]">Clear optional paper</button> : null}
        </fieldset> : null}

        <div className={unified ? 'order-1' : undefined}>
          <label htmlFor="bw-copies" className="text-sm font-semibold text-slate-900">Copies</label>
          <div className="mt-3 flex w-full max-w-56 items-stretch">
            <button type="button" onClick={() => changeCopies(-1)} disabled={Number(copies) <= 1} className="flex size-11 shrink-0 items-center justify-center rounded-l-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50" aria-label="Decrease copies">−</button>
            <PositiveQuantityInput id="bw-copies" value={copies}  inputMode="numeric" className="min-h-11 min-w-0 flex-1 border-y border-slate-300 bg-white px-3 text-center font-semibold text-slate-950 outline-none focus-visible:z-10 focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30" onValueChange={value => { typeCopies(value) }} />
            <button type="button" onClick={() => changeCopies(1)} disabled={Number(copies) >= postgresIntegerMaximum} className="flex size-11 shrink-0 items-center justify-center rounded-r-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50" aria-label="Increase copies">+</button>
          </div>
        </div>

        <div className={unified ? 'order-3 sm:col-span-2' : undefined}><FinishingSelection value={finishing} onChange={value => setFinishing(value as BwFinishingCode)} availability={initialConfiguration.finishing_availability} quantity={folderQuantity} onQuantityChange={setFolderQuantity} /></div>

        {finishing === 'lamination' ? <div className="order-4 rounded-lg sm:col-span-2 border border-blue-100 bg-blue-50/60 p-4 sm:p-5">
          <h3 className="text-sm font-semibold text-slate-900">Pages to laminate</h3>
          <p className="mt-1 text-sm text-slate-600">Select the pages you want laminated and set the quantity for each.</p>
          <div className="mt-4 max-h-80 space-y-2 overflow-y-auto">{initialConfiguration.files.flatMap((file) => Array.from({ length: file.page_count }, (_, index) => {
            const page = index + 1; const key = `${file.id}:${page}`; const isBlank = blankPages.has(key); const isPrintable = printablePages.has(key); const selected = isPrintable && key in lamination
            const laminationQuantity = lamination[key] ?? 0
            const copyCount = Number(copies)
            const maximumLaminationQuantity = Number.isSafeInteger(copyCount) && copyCount >= 1 ? Math.min(copyCount, postgresIntegerMaximum) : 1
            return <div key={key} className="grid gap-3 rounded-lg border border-slate-200 bg-white p-3 sm:grid-cols-[minmax(0,1fr)_14rem] sm:items-center">
              <div className="flex min-w-0 items-start gap-3">
                <input id={`laminate-${key}`} type="checkbox" disabled={!isPrintable} checked={selected} onChange={(event) => setLamination((current) => { const next = { ...current }; if (event.target.checked) next[key] = Math.max(1, Number(copies) || 1); else delete next[key]; return next })} className="mt-0.5 size-4 shrink-0 accent-[#315fdc] outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed" />
                <label htmlFor={`laminate-${key}`} className={`min-w-0 break-words text-sm leading-5 ${isPrintable ? 'text-slate-800' : 'text-slate-400'}`}>{file.original_file_name} — Page {page}{isBlank ? ' (blank — skipped)' : !isPrintable ? ' (analysis unavailable)' : ''}</label>
              </div>
              <div>
                <label htmlFor={`lamination-quantity-${key}`} className="text-xs font-semibold text-slate-600">Quantity</label>
                <div className="mt-1 flex w-full items-stretch">
                  <button type="button" onClick={() => changeLaminationQuantity(key, -1)} disabled={!selected || !isPrintable || laminationQuantity <= 1} className="flex size-11 shrink-0 items-center justify-center rounded-l-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-400" aria-label={`Decrease lamination quantity for ${file.original_file_name} page ${page}`}>−</button>
                  <PositiveQuantityInput id={`lamination-quantity-${key}`} aria-label={`Lamination quantity for ${file.original_file_name} page ${page}`} disabled={!selected || !isPrintable} value={lamination[key] ?? ''}  inputMode="numeric" className="min-h-11 min-w-0 flex-1 border-y border-slate-300 bg-white px-2 text-center text-sm font-semibold text-slate-950 outline-none focus-visible:z-10 focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-400" onValueChange={value => { typeLaminationQuantity(key, value) }} max={Math.max(1, Number(copies))} />
                  <button type="button" onClick={() => changeLaminationQuantity(key, 1)} disabled={!selected || !isPrintable || laminationQuantity >= maximumLaminationQuantity} className="flex size-11 shrink-0 items-center justify-center rounded-r-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-400" aria-label={`Increase lamination quantity for ${file.original_file_name} page ${page}`}>+</button>
                </div>
              </div>
            </div>
          }))}</div>
        </div> : null}
      </fieldset>
      {message ? saving && messageTone === 'info' ? <OrderProcessingStatus className="mt-5" label="Saving" /> : <StatusNotice tone={messageTone} role={messageTone === 'info' ? 'status' : undefined} className="mt-5 font-medium">{message}</StatusNotice> : null}
      {unified ? <button type="submit" disabled={saving || !saveState.needsSave} aria-busy={saving} className="ml-0 mt-5 flex h-9 w-[75%] max-w-[21rem] items-center justify-center rounded-md border border-[#2563eb] bg-white px-4 text-sm font-semibold text-[#2563eb] outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#2563eb] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:h-10">{saving ? 'Saving…' : 'Save'}</button> : null}
    </section>
    {!unified ? <div className="mx-auto mt-4 flex w-full max-w-xl flex-col gap-3">
      <button disabled={saving} aria-busy={saving} className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold !text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">{saving ? 'Calculating Cost...' : 'Proceed to Cost Summary'}</button>
    </div> : null}
  </form>
}
