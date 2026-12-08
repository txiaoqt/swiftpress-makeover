'use client'

import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { printSelection } from '@/lib/order/configuration-save'
import { useUnifiedOrder } from '../../../../../../components/order/unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'

import { FinishingSelection } from '@/components/order/finishing-selection'

import { useActionState, useState } from 'react'
import { useRouter } from 'next/navigation'
import { isValidColoredStockSize, type ColoredPaperSize, type ColoredPaperStock, type ColoredPrintConfiguration } from '../../../../../../lib/order/registered-customer-colored-print'
import { postgresIntegerMaximum } from '../../../../../../lib/order/registered-customer-book-binding-configuration'
import { saveGuestColoredPrintConfiguration, saveGuestColoredPrintConfigurationInline, type GuestServiceConfigurationState } from './actions'

const initial: GuestServiceConfigurationState = { status: 'idle', message: '' }
const stocks: Array<{ value: ColoredPaperStock; label: string }> = [
  { value: 'c2s_glossy_120', label: 'C2S Glossy — 120 gsm' },
  { value: 'c2s_glossy_150', label: 'C2S Glossy — 150 gsm' },
  { value: 'c2s_matte_150', label: 'C2S Matte — 150 gsm' },
]

export function GuestColoredPrintForm({ configuration, printablePageKeys }: { configuration: ColoredPrintConfiguration; printablePageKeys: string[] }) {
  const printable = new Set(printablePageKeys)
  const unified = useUnifiedOrder()
  const router = useRouter()
  async function saveInline(previous: GuestServiceConfigurationState, formData: FormData): Promise<GuestServiceConfigurationState> {
    if (!saveState.needsSave) return initial
    if (!unified) return saveGuestColoredPrintConfiguration(configuration.submission_id, previous, formData)
    unified.start()
    try {
      const result = await saveGuestColoredPrintConfigurationInline(configuration.submission_id, formData)
      if (result.status === 'session-ended') { router.replace('/guest/session-ended'); return initial }
      if (result.status === 'accepted') { saveState.markSaved(); unified.saved(); return initial }
      return result
    } finally { unified.finish() }
  }
  const [state, action, pending] = useActionState(saveInline, initial)
  const [stock, setStock] = useState<ColoredPaperStock | null>(unified?.preferences.paperStock !== undefined ? unified.preferences.paperStock : configuration.paper_stock)
  const [size, setSize] = useState<ColoredPaperSize>(unified?.preferences.paperSize ?? configuration.paper_size ?? 'a4')
  const [copies, setCopies] = useState(unified?.preferences.copies ?? initialQuantity(configuration.quantity))
  const [finishing, setFinishing] = useState<string>(configuration.finishing_items[0]?.finishing_code ?? 'none')
  const [folderQuantity, setFolderQuantity] = useState(String(configuration.finishing_items[0]?.quantity ?? 1))
  const [lamination, setLamination] = useState<Record<string, number>>(() => Object.fromEntries(configuration.finishing_items.filter((item) => item.finishing_code === 'lamination' && item.target_file_id && item.target_page_number && printable.has(`${item.target_file_id}:${item.target_page_number}`)).map((item) => [`${item.target_file_id}:${item.target_page_number}`, item.quantity])))
  const saveState = useConfigurationSave(JSON.stringify([configuration.submission_id, configuration.files, printablePageKeys]),
    printSelection(size, stock, copies, finishing, folderQuantity, lamination),
    printSelection(configuration.paper_size, configuration.paper_stock, configuration.quantity, configuration.finishing_items[0]?.finishing_code ?? 'none',
      configuration.finishing_items[0]?.quantity ?? 1, Object.fromEntries(configuration.finishing_items.filter(item => item.finishing_code === 'lamination').map(item => [`${item.target_file_id}:${item.target_page_number}`, item.quantity]))),
    { confirmedCurrent: unified?.current, invalidate: unified?.current ? unified.invalidate : undefined, reconcile: unified && !unified.current && !unified.frozen ? unified.recheck : undefined })
  const formId = `guest-colored-configuration-${configuration.submission_id}`

  function updateCopies(next: number) {
    if (!Number.isSafeInteger(next) || next < 1 || next > postgresIntegerMaximum) return
    setCopies(String(next))
    unified?.stage?.({ copies: String(next) })
    setLamination((current) => Object.fromEntries(Object.entries(current).map(([key, quantity]) => [key, Math.min(quantity, next)])))
  }
  function typeQuantity(key: string, value: string) {
    if (!/^[1-9][0-9]*$/.test(value)) return
    const next = Number(value)
    if (Number.isSafeInteger(next) && next <= Number(copies)) setLamination((current) => ({ ...current, [key]: next }))
  }
  function changeQuantity(key: string, delta: number) {
    setLamination((current) => ({ ...current, [key]: Math.min(Number(copies), Math.max(1, (current[key] ?? 1) + delta)) }))
  }
  function chooseStock(value: ColoredPaperStock | null) {
    const nextSize = isValidColoredStockSize(value, size) ? size : 'a4'
    setStock(value)
    setSize(nextSize)
    unified?.stage?.({ paperStock: value, paperSize: nextSize })
  }

  return <>
    <section className="mt-8 min-w-0 rounded-2xl border border-slate-200 bg-white p-4 shadow-md sm:p-7">
      <h2 className={unified ? 'sr-only' : 'text-2xl font-bold text-[#19285f]'}>Print Preferences</h2>
      <form id={formId} action={action} className="mt-7 min-w-0 rounded-xl border border-[#d8def1] bg-[#edf0ff] p-4 sm:p-7">
        <fieldset disabled={pending} className={unified ? 'grid gap-6 sm:grid-cols-2' : 'space-y-6'}>
          <fieldset><legend className="text-sm font-semibold text-slate-900">Paper Size</legend><div className="mt-3 grid min-w-0 grid-cols-2 gap-2 sm:grid-cols-4">{(['short', 'a4', 'long', 'a5'] as const).map((value) => <label key={value} className={'min-w-0 ' + (isValidColoredStockSize(stock, value) ? 'cursor-pointer' : 'cursor-not-allowed')}><input className="peer sr-only" type="radio" name="paper_size" value={value} checked={size === value} disabled={!isValidColoredStockSize(stock, value)} onChange={() => { setSize(value); unified?.stage?.({ paperSize: value, paperStock: stock }) }} /><span className="flex min-h-12 items-center justify-center rounded-lg border border-slate-300 bg-white font-semibold peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-disabled:bg-slate-100 peer-disabled:text-slate-400">{value === 'a4' ? 'A4' : value === 'a5' ? 'A5' : value === 'short' ? 'Short' : 'Long'}</span></label>)}</div><p className="mt-2 text-xs text-slate-600">Unavailable sizes are disabled for the selected paper.</p></fieldset>
          <fieldset className={unified ? 'order-2 sm:col-span-2' : undefined}><legend className="text-sm font-semibold text-slate-900">Optional Paper</legend><p className="mt-1 text-sm text-slate-600">Leave unselected to use standard bond paper.</p><input type="hidden" name="paper_stock" value={stock ?? ''} /><div className="mt-3 grid min-w-0 gap-2 sm:grid-cols-3">{stocks.map((option) => <button type="button" key={option.value} aria-pressed={stock === option.value} onClick={() => chooseStock(stock === option.value ? null : option.value)} className={`min-h-12 min-w-0 rounded-lg border px-3 text-sm font-semibold ${stock === option.value ? 'border-[#315fdc] bg-[#315fdc] text-white' : 'border-slate-300 bg-white text-slate-900'}`}>{option.label}</button>)}</div>{stock ? <button type="button" onClick={() => chooseStock(null)} className="mt-2 rounded px-2 py-1 text-sm font-semibold text-[#315fdc]">Clear optional paper</button> : null}</fieldset>
          <div className={unified ? 'order-1' : undefined}><label htmlFor="guest-colored-copies" className="text-sm font-semibold text-slate-900">Copies</label><div className="mt-3 flex w-full min-w-0 max-w-xs items-center gap-2"><button type="button" onClick={() => updateCopies(Number(copies) - 1)} disabled={Number(copies) <= 1} aria-label="Decrease copies" className="size-12 shrink-0 rounded-lg border border-slate-200 bg-white text-2xl text-[#243b81] disabled:opacity-50">−</button><PositiveQuantityInput id="guest-colored-copies" name="quantity" inputMode="numeric" autoComplete="off" value={copies}  className="min-h-12 min-w-0 flex-1 rounded-lg border border-slate-300 bg-white px-3 text-center font-semibold" onValueChange={value => { updateCopies(Number(value)) }} /><button type="button" onClick={() => updateCopies(Number(copies) + 1)} disabled={Number(copies) >= postgresIntegerMaximum} aria-label="Increase copies" className="size-12 shrink-0 rounded-lg border border-slate-200 bg-white text-2xl text-[#243b81] disabled:opacity-50">+</button></div></div>
          <div className={unified ? 'order-3 sm:col-span-2' : undefined}><FinishingSelection value={finishing} onChange={value => setFinishing(value)} availability={configuration.finishing_availability} quantity={folderQuantity} onQuantityChange={setFolderQuantity} /></div>
          {finishing === 'lamination' ? <fieldset className={unified ? 'order-4 sm:col-span-2' : undefined}><legend className="font-bold text-[#19285f]">Pages to laminate</legend><p className="mt-2 text-sm text-slate-600">Only analyzed printable pages can be selected.</p><div className="mt-3 max-h-80 space-y-3 overflow-y-auto rounded-xl border p-4">{configuration.files.flatMap((file) => Array.from({ length: file.page_count }, (_, index) => {
            const page = index + 1, key = `${file.id}:${page}`, available = printable.has(key), selected = key in lamination, count = lamination[key] ?? 0
            return <div key={key} className="grid min-w-0 gap-3 rounded-lg border border-slate-200 bg-white p-3 sm:grid-cols-[minmax(0,1fr)_13rem] sm:items-center"><div className="flex min-w-0 items-start gap-3"><input id={`guest-colored-laminate-${key}`} type="checkbox" disabled={!available} checked={selected} onChange={(event) => setLamination((current) => { const next = { ...current }; if (event.target.checked) next[key] = Number(copies); else delete next[key]; return next })} className="mt-0.5 size-4 accent-[#315fdc]" /><label htmlFor={`guest-colored-laminate-${key}`} className={`min-w-0 break-words text-sm ${available ? 'text-slate-800' : 'text-slate-400'}`}>{file.original_file_name} — Page {page}{available ? '' : ' (unavailable or blank)'}</label></div><div><label htmlFor={`guest-colored-quantity-${key}`} className="text-xs font-semibold text-slate-600">Quantity</label><div className="mt-1 flex items-stretch"><button type="button" onClick={() => changeQuantity(key, -1)} disabled={!selected || count <= 1} aria-label={`Decrease lamination quantity for ${file.original_file_name} page ${page}`} className="size-11 shrink-0 rounded-l-lg border border-slate-300 bg-white text-xl text-[#243b81] disabled:bg-slate-100">−</button><PositiveQuantityInput id={`guest-colored-quantity-${key}`} disabled={!selected} value={selected ? count : ''}  inputMode="numeric" aria-label={`Lamination quantity for ${file.original_file_name} page ${page}`} className="min-w-0 flex-1 border-y border-slate-300 bg-white px-2 text-center text-sm font-semibold disabled:bg-slate-100" onValueChange={value => { typeQuantity(key, value) }} max={Math.max(1, Number(copies))} /><button type="button" onClick={() => changeQuantity(key, 1)} disabled={!selected || count >= Number(copies)} aria-label={`Increase lamination quantity for ${file.original_file_name} page ${page}`} className="size-11 shrink-0 rounded-r-lg border border-slate-300 bg-white text-xl text-[#243b81] disabled:bg-slate-100">+</button></div>{selected ? <input type="hidden" name={`lamination_quantity:${file.id}:${page}`} value={count} /> : null}</div></div>
          }))}</div></fieldset> : null}
        </fieldset>
        {state.message ? <p role="alert" className="mt-5 rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-900">{state.message}</p> : null}
        {unified ? <button type="submit" disabled={pending || !saveState.needsSave} aria-busy={pending} className="ml-0 mt-5 flex h-9 w-[75%] max-w-[21rem] items-center justify-center rounded-md border border-[#2563eb] bg-white px-4 text-sm font-semibold text-[#2563eb] outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#2563eb] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:h-10">{pending ? 'Saving…' : 'Save'}</button> : null}
      </form>
    </section>
    {!unified && <div className="mx-auto mt-6 w-full sm:w-[70%]"><button form={formId} disabled={pending || !saveState.needsSave} aria-busy={pending} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white disabled:opacity-60">{pending ? 'Calculating…' : 'Proceed to Cost Summary'}</button></div>}
  </>
}
