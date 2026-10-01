'use client'

import { useRef, useState, type FormEvent } from 'react'
import { useRouter } from 'next/navigation'
import { StatusNotice, type StatusNoticeTone } from '@/components/ui/status-notice'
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
const finishingOptions: Array<{ value: BwFinishingCode; label: string }> = [
  { value: 'none', label: 'None' }, { value: 'staple', label: 'Staple' },
  { value: 'folder', label: 'Folder' }, { value: 'lamination', label: 'Lamination' },
]

export function BwPrintConfigurationForm({ initialConfiguration, blankPageKeys, printablePageKeys }: { initialConfiguration: BwPrintConfiguration | ColoredPrintConfiguration; blankPageKeys: string[]; printablePageKeys: string[] }) {
  const router = useRouter()
  const isColored = initialConfiguration.service_code === 'colored_print'
  const inFlight = useRef(false)
  const [paperSize, setPaperSize] = useState<BwPaperSize | ColoredPaperSize | null>(initialConfiguration.paper_size)
  const [paperStock, setPaperStock] = useState<ColoredPaperStock | null>(
    'paper_stock' in initialConfiguration ? initialConfiguration.paper_stock : null,
  )
  const [copies, setCopies] = useState(String(initialConfiguration.quantity))
  const [finishing, setFinishing] = useState<BwFinishingCode>(initialConfiguration.finishing_items[0]?.finishing_code ?? 'none')
  const [folderQuantity, setFolderQuantity] = useState(String(initialConfiguration.finishing_items.find((item) => item.finishing_code === 'folder')?.quantity ?? 1))
  const blankPages = new Set(blankPageKeys)
  const printablePages = new Set(printablePageKeys)
  const [lamination, setLamination] = useState<Record<string, number>>(() => Object.fromEntries(initialConfiguration.finishing_items.filter((item) => item.finishing_code === 'lamination' && item.target_file_id && item.target_page_number && printablePages.has(`${item.target_file_id}:${item.target_page_number}`)).map((item) => [`${item.target_file_id}:${item.target_page_number}`, item.quantity])))
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<StatusNoticeTone>('info')
  const [saving, setSaving] = useState(false)

  function changeCopies(delta: number) {
    const current = Number(copies)
    updateCopies(Number.isSafeInteger(current) ? Math.min(postgresIntegerMaximum, Math.max(1, current + delta)) : 1)
  }

  function updateCopies(next: number) {
    if (!Number.isSafeInteger(next) || next < 1 || next > postgresIntegerMaximum) return
    setCopies(String(next))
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

  function changeFolderQuantity(delta: number) {
    const current = Number(folderQuantity)
    setFolderQuantity(String(Number.isSafeInteger(current) ? Math.min(postgresIntegerMaximum, Math.max(1, current + delta)) : 1))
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
    setPaperStock(nextStock)
    setPaperSize((current) => {
      if (current && isValidColoredStockSize(nextStock, current as ColoredPaperSize)) return current
      return nextStock === null ? 'short' : 'a4'
    })
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (inFlight.current) return
    inFlight.current = true; setSaving(true); setMessageTone('info'); setMessage('Saving preferences and calculating the trusted cost...')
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
        folder_quantity: finishing === 'folder' ? folderQuantity : null,
        lamination_targets: finishing === 'lamination' ? targets : [],
      })
      if (result.status === 'error') { setMessageTone('error'); setMessage(result.message); return }
      router.push(result.reviewPath)
    } catch { setMessageTone('error'); setMessage('Preferences could not be saved. Please try again.') }
    finally { inFlight.current = false; setSaving(false) }
  }

  return <form onSubmit={submit} noValidate>
    <section aria-labelledby="print-preferences-heading" className="mt-8 rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
      <h2 id="print-preferences-heading" className="text-2xl font-bold text-[#19285f]">Print Preferences</h2>
      <fieldset disabled={saving} className="mt-5 space-y-6">
        <fieldset>
          <legend className="text-sm font-semibold text-slate-900">Paper Size</legend>
          <div className={`mt-3 grid gap-2 ${isColored ? 'grid-cols-2 sm:grid-cols-4' : 'grid-cols-3'}`}>
            {(isColored ? coloredPaperSizes : paperSizes).map((option) => {
              const disabled = isColored && !isValidColoredStockSize(paperStock, option.value as ColoredPaperSize)
              return <label key={option.value} className={disabled ? 'cursor-not-allowed' : 'cursor-pointer'}>
                <input className="peer sr-only" type="radio" name="paper_size" disabled={disabled} checked={paperSize === option.value} onChange={() => setPaperSize(option.value)} />
                <span className="flex min-h-11 items-center justify-center rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-slate-900 outline-none transition-colors peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc] peer-focus-visible:ring-offset-2 peer-disabled:border-slate-200 peer-disabled:bg-slate-100 peer-disabled:text-slate-400">{option.label}</span>
              </label>
            })}
          </div>
          <p className="mt-2 text-xs text-slate-600">Unavailable sizes are disabled for the selected paper.</p>
        </fieldset>

        {isColored ? <fieldset>
          <legend className="text-sm font-semibold text-slate-900">Optional Paper</legend>
          <p className="mt-1 text-sm text-slate-600">Leave unselected to use standard bond paper.</p>
          <div className="mt-3 grid gap-2 sm:grid-cols-3">{optionalPaperStocks.map((stock) => <button key={stock.value} type="button" aria-pressed={paperStock === stock.value} onClick={() => changePaperStock(paperStock === stock.value ? null : stock.value)} className={`min-h-11 rounded-lg border px-3 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 ${paperStock === stock.value ? 'border-[#315fdc] bg-[#315fdc] text-white' : 'border-slate-300 bg-white text-slate-900 hover:border-[#315fdc]'}`}>{stock.label}</button>)}</div>
          {paperStock ? <button type="button" onClick={() => changePaperStock(null)} className="mt-2 rounded px-2 py-1 text-sm font-semibold text-[#315fdc] outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#315fdc]">Clear optional paper</button> : null}
        </fieldset> : null}

        <div>
          <label htmlFor="bw-copies" className="text-sm font-semibold text-slate-900">Copies</label>
          <div className="mt-3 flex w-full max-w-56 items-stretch">
            <button type="button" onClick={() => changeCopies(-1)} disabled={Number(copies) <= 1} className="flex size-11 shrink-0 items-center justify-center rounded-l-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50" aria-label="Decrease copies">−</button>
            <input id="bw-copies" value={copies} onChange={(event) => typeCopies(event.target.value)} inputMode="numeric" className="min-h-11 min-w-0 flex-1 border-y border-slate-300 bg-white px-3 text-center font-semibold text-slate-950 outline-none focus-visible:z-10 focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30" />
            <button type="button" onClick={() => changeCopies(1)} disabled={Number(copies) >= postgresIntegerMaximum} className="flex size-11 shrink-0 items-center justify-center rounded-r-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50" aria-label="Increase copies">+</button>
          </div>
        </div>

        <div>
          <label htmlFor="bw-finishing" className="block text-sm font-semibold text-slate-900">Finishing</label>
          <select id="bw-finishing" value={finishing} onChange={(event) => setFinishing(event.target.value as BwFinishingCode)} className="mt-3 min-h-11 w-full max-w-md rounded-lg border border-slate-300 bg-white px-4 text-slate-950 outline-none focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30">{finishingOptions.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}</select>
        </div>

        {finishing === 'folder' ? <div className="rounded-lg border border-blue-100 bg-blue-50/60 p-4">
          <label htmlFor="folder-quantity" className="text-sm font-semibold text-slate-900">Folder quantity</label>
          <div className="mt-3 flex w-full max-w-56 items-stretch">
            <button type="button" onClick={() => changeFolderQuantity(-1)} disabled={Number(folderQuantity) <= 1} className="flex size-11 shrink-0 items-center justify-center rounded-l-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50" aria-label="Decrease folder quantity">−</button>
            <input id="folder-quantity" value={folderQuantity} onChange={(event) => setFolderQuantity(event.target.value)} inputMode="numeric" className="min-h-11 min-w-0 flex-1 border-y border-slate-300 bg-white px-3 text-center font-semibold text-slate-950 outline-none focus-visible:z-10 focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30" />
            <button type="button" onClick={() => changeFolderQuantity(1)} disabled={Number(folderQuantity) >= postgresIntegerMaximum} className="flex size-11 shrink-0 items-center justify-center rounded-r-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50" aria-label="Increase folder quantity">+</button>
          </div>
        </div> : null}

        {finishing === 'lamination' ? <div className="rounded-lg border border-blue-100 bg-blue-50/60 p-4 sm:p-5">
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
                  <input id={`lamination-quantity-${key}`} aria-label={`Lamination quantity for ${file.original_file_name} page ${page}`} disabled={!selected || !isPrintable} value={lamination[key] ?? ''} onChange={(event) => typeLaminationQuantity(key, event.target.value)} inputMode="numeric" className="min-h-11 min-w-0 flex-1 border-y border-slate-300 bg-white px-2 text-center text-sm font-semibold text-slate-950 outline-none focus-visible:z-10 focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-400" />
                  <button type="button" onClick={() => changeLaminationQuantity(key, 1)} disabled={!selected || !isPrintable || laminationQuantity >= maximumLaminationQuantity} className="flex size-11 shrink-0 items-center justify-center rounded-r-lg border border-slate-300 bg-white text-xl font-semibold text-[#243b81] outline-none transition-colors hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-400" aria-label={`Increase lamination quantity for ${file.original_file_name} page ${page}`}>+</button>
                </div>
              </div>
            </div>
          }))}</div>
        </div> : null}
      </fieldset>
      {message ? <StatusNotice tone={messageTone} role={messageTone === 'info' ? 'status' : undefined} className="mt-5 font-medium">{message}</StatusNotice> : null}
    </section>
    <div className="mx-auto mt-4 flex w-full max-w-xl flex-col gap-3">
      <button disabled={saving} aria-busy={saving} className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold !text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">{saving ? 'Calculating Cost...' : 'Proceed to Cost Summary'}</button>
    </div>
  </form>
}
