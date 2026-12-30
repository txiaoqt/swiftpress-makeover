'use client'

import { useDocumentAutosave } from '@/components/order/use-document-autosave'
import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { printSelection } from '@/lib/order/configuration-save'
import { useUnifiedOrder } from '../../../../../components/order/unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'

import { FinishingSelection } from '@/components/order/finishing-selection'
import { finishingForPaper, finishingIssue, isPhysicalFinishing } from '@/lib/order/finishing-semantics'

import { useRef, useState, type FormEvent } from 'react'
import { useRouter } from '@/web/nav'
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

export function BwPrintConfigurationForm({ initialConfiguration, printablePageKeys }: { initialConfiguration: BwPrintConfiguration | ColoredPrintConfiguration; blankPageKeys: string[]; printablePageKeys: string[] }) {
  const router = useRouter()
  const unified = useUnifiedOrder()
  const isColored = initialConfiguration.service_code === 'colored_print'
  const inFlight = useRef(false)
  const automatic = !!unified?.autosave
  const needsInitialQuote = automatic && initialConfiguration.paper_size === null
  const [paperSize, setPaperSize] = useState<BwPaperSize | ColoredPaperSize | null>(unified?.preferences.paperSize ?? initialConfiguration.paper_size ?? (needsInitialQuote ? (isColored && 'paper_stock' in initialConfiguration && initialConfiguration.paper_stock ? 'a4' : 'short') : null))
  const [paperStock, setPaperStock] = useState<ColoredPaperStock | null>(
    unified?.preferences.paperStock !== undefined ? unified.preferences.paperStock : 'paper_stock' in initialConfiguration ? initialConfiguration.paper_stock : null,
  )
  const [copies, setCopies] = useState(unified?.preferences.copies ?? initialQuantity(initialConfiguration.quantity))
  const [finishing, setFinishing] = useState<BwFinishingCode>(unified?.preferences.finishingCode ?? (initialConfiguration.finishing_items[0]?.finishing_code === 'lamination' ? 'none' : initialConfiguration.finishing_items[0]?.finishing_code ?? 'none'))
  const [folderQuantity, setFolderQuantity] = useState(unified?.preferences.finishingQuantity ?? String(initialConfiguration.finishing_items.find((item) => (item.finishing_code === 'folder' || isPhysicalFinishing(item.finishing_code)))?.quantity ?? 1))


  const lamination: Record<string, number> = {}
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<StatusNoticeTone>('info')
  const [saving, setSaving] = useState(false)
  const savedFinishing = initialConfiguration.finishing_items[0]?.finishing_code ?? 'none'
  const saveState = useConfigurationSave(JSON.stringify([initialConfiguration.submission_id, initialConfiguration.files, printablePageKeys]),
    printSelection(paperSize, isColored ? paperStock : null, copies, finishing, folderQuantity, lamination),
    printSelection(initialConfiguration.paper_size, 'paper_stock' in initialConfiguration ? initialConfiguration.paper_stock : null,
      initialConfiguration.quantity, savedFinishing, initialConfiguration.finishing_items[0]?.quantity ?? 1,
      Object.fromEntries(initialConfiguration.finishing_items.filter(item => item.finishing_code === 'lamination').map(item => [`${item.target_file_id}:${item.target_page_number}`, item.quantity]))),
    { deferRecheck: unified?.autosave, confirmedCurrent: unified?.current, invalidate: unified?.current ? unified.invalidate : undefined, reconcile: unified && !unified.current && !unified.frozen && !unified.savingPreferences ? unified.recheck : undefined })
  const stockIssue = finishingIssue(initialConfiguration.finishing_availability, finishing, folderQuantity)

  const autosave = useDocumentAutosave(automatic, saveState.key,
    !stockIssue && saveState.needsSave && !!paperSize && ((needsInitialQuote && !!unified?.analysisReady) || Object.keys(unified?.preferences ?? {}).length > 0), !!(unified?.savingPreferences || unified?.frozen))



  function changeCopies(delta: number) {
    const current = Number(copies)
    updateCopies(Number.isSafeInteger(current) ? Math.min(postgresIntegerMaximum, Math.max(1, current + delta)) : 1)
  }

  function updateCopies(next: number) {
    if (!Number.isSafeInteger(next) || next < 1 || next > postgresIntegerMaximum) return
    if (automatic && String(next) === copies) return
    setCopies(String(next))
    unified?.stage?.({ copies: String(next) })

  }

  function typeCopies(value: string) {
    if (!/^[1-9][0-9]*$/.test(value)) return
    updateCopies(Number(value))
  }






  function choosePaper(next: NonNullable<typeof paperSize>, stock = paperStock) {
    if (automatic && next === paperSize && stock === paperStock) return
    setPaperSize(next)
    const matched = automatic ? finishingForPaper(finishing, next) : undefined
    if (matched) setFinishing(matched)
    unified?.stage?.({ paperSize: next, ...(isColored ? { paperStock: stock } : {}), ...(matched ? { finishingCode: matched } : {}) })
  }

  function changePaperStock(nextStock: ColoredPaperStock | null) {
    const nextSize = paperSize && isValidColoredStockSize(nextStock, paperSize as ColoredPaperSize) ? paperSize : nextStock === null ? 'short' : 'a4'
    setPaperStock(nextStock)
    choosePaper(nextSize, nextStock)
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (stockIssue || inFlight.current || !saveState.needsSave || (automatic && unified?.savingPreferences)) return
    if (initialConfiguration.finishing_availability !== null && finishing === 'folder') {
      setMessageTone('error'); setMessage('Choose Short or Long for Folder before continuing.'); return
    }
    if (automatic) {
      autosave.begin()
      saveState.requireSave()
      unified?.beginPreferences?.()
    } else unified?.start()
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
      if (!autosave.isLatest()) { setMessage(''); return }
      if (result.status === 'error') { setMessageTone('error'); setMessage(result.message); return }
      saveState.markSaved()
      setMessage('')
      if (automatic && unified?.acceptQuote?.(result.preview)) return
      if (automatic) unified?.showPreview?.(result.preview)
      if (unified) unified.saved()
      else router.push(result.reviewPath)
    } catch { if (!autosave.isLatest()) { setMessage(''); return }
      setMessageTone('error'); setMessage('Preferences could not be saved. Please try again.') }
    finally { inFlight.current = false; setSaving(false); unified?.finish() }
  }

  return <form ref={autosave.form} onSubmit={submit} noValidate>
    <section aria-labelledby="print-preferences-heading" className="mt-8 min-w-0 rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
      <h2 id="print-preferences-heading" className={unified ? 'sr-only' : 'text-2xl font-bold text-[#19285f]'}>Print Preferences</h2>
      <fieldset disabled={saving && !automatic} className={unified ? 'grid gap-6 sm:grid-cols-2' : 'mt-5 space-y-6'}>
        <fieldset>
          <legend className="text-sm font-semibold text-slate-900">Paper Size</legend>
          <div className={`mt-3 grid min-w-0 gap-2 ${isColored ? 'grid-cols-2 sm:grid-cols-4' : 'grid-cols-3'}`}>
            {(isColored ? coloredPaperSizes : paperSizes).map((option) => {
              const disabled = isColored && !isValidColoredStockSize(paperStock, option.value as ColoredPaperSize)
              return <label key={option.value} className={`min-w-0 ${disabled ? 'cursor-not-allowed' : 'cursor-pointer'}`}>
                <input className="peer sr-only" type="radio" name="paper_size" disabled={disabled} checked={paperSize === option.value} onChange={() => choosePaper(option.value)} />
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

        <div className={unified ? 'order-3 sm:col-span-2' : undefined}><FinishingSelection paperSize={automatic ? paperSize : undefined} prices={unified?.prices} value={finishing} onChange={value => { setFinishing(value as BwFinishingCode); unified?.stage({ finishingCode: value as NonNullable<typeof unified>['preferences']['finishingCode'] }) }} availability={initialConfiguration.finishing_availability} quantity={folderQuantity} onQuantityChange={value => { setFolderQuantity(value); unified?.stage({ finishingQuantity: value }) }} /></div>


      </fieldset>
      {message && !stockIssue ? saving && messageTone === 'info' ? <OrderProcessingStatus className="mt-5" label="Saving" /> : <StatusNotice tone={messageTone} role={messageTone === 'info' ? 'status' : undefined} className="mt-5 font-medium">{message}</StatusNotice> : null}
      {stockIssue ? null : automatic && !(message && messageTone === 'error') ? <p role="status" className="mt-3 text-sm text-slate-600">{saving ? '' : unified?.savingPreferences ? 'Updating cost…' : saveState.needsSave ? 'Changes save automatically.' : 'Preferences saved'}</p> : unified ? <button type="submit" disabled={saving || !saveState.needsSave} aria-busy={saving} className="ml-0 mt-5 flex h-9 w-[75%] max-w-[21rem] items-center justify-center rounded-md border border-[#2563eb] bg-white px-4 text-sm font-semibold text-[#2563eb] outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#2563eb] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:h-10">{saving ? 'Saving…' : automatic ? 'Retry' : 'Save'}</button> : null}
    </section>
    {!unified ? <div className="mx-auto mt-4 flex w-full max-w-xl flex-col gap-3">
      <button disabled={saving || !!stockIssue} aria-busy={saving} className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold !text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">{saving ? 'Calculating Cost...' : 'Proceed to Cost Summary'}</button>
    </div> : null}
  </form>
}
