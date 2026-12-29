'use client'

import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { printSelection } from '@/lib/order/configuration-save'
import { useUnifiedOrder } from '../../../../../../components/order/unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'

import { finishingIssue } from '@/lib/order/finishing-semantics'
import { FinishingSelection } from '@/components/order/finishing-selection'

import { useActionState, useState } from 'react'
import { useRouter } from '@/web/nav'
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

  const unified = useUnifiedOrder()
  const router = useRouter()
  async function saveInline(previous: GuestServiceConfigurationState, formData: FormData): Promise<GuestServiceConfigurationState> {
    if (stockIssue || !saveState.needsSave) return initial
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
  const [finishing, setFinishing] = useState<string>(unified?.preferences.finishingCode ?? (configuration.finishing_items[0]?.finishing_code === 'lamination' ? 'none' : configuration.finishing_items[0]?.finishing_code ?? 'none'))
  const [folderQuantity, setFolderQuantity] = useState(unified?.preferences.finishingQuantity ?? String(configuration.finishing_items[0]?.quantity ?? 1))
  const lamination: Record<string, number> = {}
  const stockIssue = finishingIssue(configuration.finishing_availability, finishing, folderQuantity)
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
          <div className={unified ? 'order-3 sm:col-span-2' : undefined}><FinishingSelection value={finishing} onChange={value => { setFinishing(value); unified?.stage({ finishingCode: value as import('../../../../../../lib/order/unified-order-state').UnifiedPreferences['finishingCode'] }) }} availability={configuration.finishing_availability} quantity={folderQuantity} onQuantityChange={value => { setFolderQuantity(value); unified?.stage({ finishingQuantity: value }) }} /></div>

        </fieldset>
        {state.message ? <p role="alert" className="mt-5 rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-900">{state.message}</p> : null}
        {unified ? <button type="submit" disabled={!!stockIssue || pending || !saveState.needsSave} aria-busy={pending} className="ml-0 mt-5 flex h-9 w-[75%] max-w-[21rem] items-center justify-center rounded-md border border-[#2563eb] bg-white px-4 text-sm font-semibold text-[#2563eb] outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#2563eb] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:h-10">{pending ? 'Saving…' : 'Save'}</button> : null}
      </form>
    </section>
    {!unified && <div className="mx-auto mt-6 w-full sm:w-[70%]"><button form={formId} disabled={!!stockIssue || pending || !saveState.needsSave} aria-busy={pending} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white disabled:opacity-60">{pending ? 'Calculating…' : 'Proceed to Cost Summary'}</button></div>}
  </>
}
