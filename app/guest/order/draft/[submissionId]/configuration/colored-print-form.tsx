'use client'
import { useActionState, useState } from 'react'
import { isValidColoredStockSize, type ColoredPaperSize, type ColoredPaperStock, type ColoredPrintConfiguration } from '../../../../../../lib/order/registered-customer-colored-print'
import { saveGuestColoredPrintConfiguration, type GuestServiceConfigurationState } from './actions'

const initial: GuestServiceConfigurationState = { status: 'idle', message: '' }
const stocks: Array<{ value: ColoredPaperStock; label: string }> = [
  { value: 'c2s_glossy_120', label: 'C2S Glossy — 120 gsm' },
  { value: 'c2s_glossy_150', label: 'C2S Glossy — 150 gsm' },
  { value: 'c2s_matte_150', label: 'C2S Matte — 150 gsm' },
]
export function GuestColoredPrintForm({ configuration }: { configuration: ColoredPrintConfiguration }) {
  const [state, action, pending] = useActionState(saveGuestColoredPrintConfiguration.bind(null, configuration.submission_id), initial)
  const [stock, setStock] = useState<ColoredPaperStock | null>(configuration.paper_stock)
  const [size, setSize] = useState<ColoredPaperSize>(configuration.paper_size ?? 'a4')
  const [finishing, setFinishing] = useState('none')
  function chooseStock(value: ColoredPaperStock | null) {
    setStock(value)
    if (!isValidColoredStockSize(value, size)) setSize('a4')
  }
  return <form action={action} className="mt-7 rounded-xl border border-[#d8def1] bg-[#edf0ff] p-5 sm:p-7">
    <fieldset disabled={pending} className="space-y-6">
      <fieldset><legend className="text-sm font-semibold text-slate-900">Paper Size</legend><div className="mt-3 grid grid-cols-2 gap-2 sm:grid-cols-4">{(['short', 'a4', 'long', 'a5'] as const).map(value => <label key={value} className={isValidColoredStockSize(stock, value) ? 'cursor-pointer' : 'cursor-not-allowed'}><input className="peer sr-only" type="radio" name="paper_size" value={value} checked={size === value} disabled={!isValidColoredStockSize(stock, value)} onChange={() => setSize(value)} /><span className="flex min-h-12 items-center justify-center rounded-lg border border-slate-300 bg-white font-semibold peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc] peer-disabled:bg-slate-100 peer-disabled:text-slate-400">{value === 'a4' ? 'A4' : value === 'a5' ? 'A5' : value === 'short' ? 'Short' : 'Long'}</span></label>)}</div><p className="mt-2 text-xs text-slate-600">Unavailable sizes are disabled for the selected paper.</p></fieldset>
      <fieldset><legend className="text-sm font-semibold text-slate-900">Optional Paper</legend><p className="mt-1 text-sm text-slate-600">Leave unselected to use standard bond paper.</p><input type="hidden" name="paper_stock" value={stock ?? ''} /><div className="mt-3 grid gap-2 sm:grid-cols-3">{stocks.map(option => <button type="button" key={option.value} aria-pressed={stock === option.value} onClick={() => chooseStock(stock === option.value ? null : option.value)} className={`min-h-12 rounded-lg border px-3 text-sm font-semibold outline-none transition focus-visible:ring-2 focus-visible:ring-[#315fdc] ${stock === option.value ? 'border-[#315fdc] bg-[#315fdc] text-white' : 'border-slate-300 bg-white text-slate-900 hover:border-[#315fdc]'}`}>{option.label}</button>)}</div>{stock ? <button type="button" onClick={() => chooseStock(null)} className="mt-2 rounded px-2 py-1 text-sm font-semibold text-[#315fdc] outline-none hover:bg-white focus-visible:ring-2 focus-visible:ring-[#315fdc]">Clear optional paper</button> : null}</fieldset>
      <label className="block text-sm font-semibold text-slate-900">Copies<input name="quantity" type="number" min={1} defaultValue={configuration.quantity} className="mt-3 block min-h-12 w-full max-w-xs rounded-lg border border-slate-300 bg-white px-4 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]" /></label>
      <label className="block text-sm font-semibold text-slate-900">Finishing<select name="finishing_code" value={finishing} onChange={event => setFinishing(event.target.value)} className="mt-3 min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]"><option value="none">None</option><option value="staple">Staple</option><option value="folder">Folder</option></select></label>
      {finishing === 'folder' ? <label className="block text-sm font-semibold text-slate-900">Folder quantity<input name="folder_quantity" type="number" min={1} className="mt-3 min-h-12 w-full max-w-xs rounded-lg border border-slate-300 bg-white px-4 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]" /></label> : null}
      <button disabled={pending} aria-busy={pending} className="min-h-12 w-full rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:opacity-60">{pending ? 'Calculating…' : 'Proceed to Cost Summary'}</button>
    </fieldset>
    {state.message ? <p role="alert" className="mt-5 rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-900">{state.message}</p> : null}
  </form>
}
