'use client'

import { useActionState, useState } from 'react'
import type { BwFinishingCode, BwPrintConfiguration } from '../../../../../../lib/order/registered-customer-bw-print'
import { postgresIntegerMaximum } from '../../../../../../lib/order/registered-customer-book-binding-configuration'
import { saveGuestBwPrintConfiguration, type GuestBwPrintState } from './actions'

const initial: GuestBwPrintState = { status: 'idle', message: '' }

export function GuestBwPrintForm({ configuration, blankPageKeys, printablePageKeys }: { configuration: BwPrintConfiguration; blankPageKeys: string[]; printablePageKeys: string[] }) {
  const blanks = new Set(blankPageKeys)
  const printable = new Set(printablePageKeys)
  const [copies, setCopies] = useState(String(configuration.quantity))
  const [finishing, setFinishing] = useState<BwFinishingCode>(configuration.finishing_items[0]?.finishing_code ?? 'none')
  const [lamination, setLamination] = useState<Record<string, number>>(() => Object.fromEntries(
    configuration.finishing_items.filter((item) => item.finishing_code === 'lamination' && item.target_file_id && item.target_page_number && printable.has(`${item.target_file_id}:${item.target_page_number}`)).map((item) => [`${item.target_file_id}:${item.target_page_number}`, item.quantity]),
  ))
  const [state, formAction, pending] = useActionState(saveGuestBwPrintConfiguration.bind(null, configuration.submission_id), initial)
  const formId = `guest-bw-configuration-${configuration.submission_id}`

  function updateCopies(next: number) {
    if (!Number.isSafeInteger(next) || next < 1 || next > postgresIntegerMaximum) return
    setCopies(String(next))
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

  return <>
    <section className="mt-8 rounded-2xl border border-slate-200 bg-white p-4 shadow-md sm:p-7">
      <h2 className="text-2xl font-bold text-[#19285f]">Print Preferences</h2>
      <form id={formId} action={formAction} noValidate className="mt-7 space-y-6 rounded-xl border border-[#d8def1] bg-[#edf0ff] p-5 sm:p-7">
        <fieldset disabled={pending} className="space-y-6">
          <fieldset><legend className="text-sm font-semibold text-slate-900">Paper Size</legend><div className="mt-3 grid grid-cols-3 gap-2">{(['short', 'a4', 'long'] as const).map((value) => <label key={value} className="cursor-pointer"><input className="peer sr-only" type="radio" name="paper_size" value={value} defaultChecked={configuration.paper_size === value} /><span className="flex min-h-12 items-center justify-center rounded-lg border border-slate-300 bg-white font-semibold peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc]">{value === 'a4' ? 'A4' : value === 'short' ? 'Short' : 'Long'}</span></label>)}</div></fieldset>
          <div><label htmlFor="guest-bw-copies" className="text-sm font-semibold text-slate-900">Copies</label><div className="mt-3 flex max-w-xs items-center gap-2"><button type="button" onClick={() => updateCopies(Number(copies) - 1)} disabled={Number(copies) <= 1} aria-label="Decrease copies" className="size-12 rounded-lg border border-slate-200 bg-white text-2xl text-[#243b81] disabled:opacity-50">−</button><input id="guest-bw-copies" name="quantity" inputMode="numeric" autoComplete="off" value={copies} onChange={(event) => { if (/^[1-9][0-9]*$/.test(event.target.value)) updateCopies(Number(event.target.value)) }} className="min-h-12 min-w-0 flex-1 rounded-lg border border-slate-300 bg-white px-3 text-center font-semibold" /><button type="button" onClick={() => updateCopies(Number(copies) + 1)} disabled={Number(copies) >= postgresIntegerMaximum} aria-label="Increase copies" className="size-12 rounded-lg border border-slate-200 bg-white text-2xl text-[#243b81] disabled:opacity-50">+</button></div></div>
          <label className="block text-sm font-semibold text-slate-900">Finishing<select name="finishing_code" value={finishing} onChange={(event) => setFinishing(event.target.value as BwFinishingCode)} className="mt-3 block min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4">{(['none', 'staple', 'folder', 'lamination'] as const).map((value) => <option key={value} value={value}>{value[0].toUpperCase() + value.slice(1)}</option>)}</select></label>
          {finishing === 'folder' ? <label className="block text-sm font-semibold text-slate-900">Folder quantity<input name="folder_quantity" inputMode="numeric" defaultValue={configuration.finishing_items[0]?.quantity ?? 1} className="mt-3 block min-h-12 w-full max-w-xs rounded-lg border border-slate-300 bg-white px-4" /></label> : null}
          {finishing === 'lamination' ? <fieldset><legend className="font-bold text-[#19285f]">Pages to laminate</legend><p className="mt-2 text-sm text-slate-600">Blank pages are skipped and cannot be selected.</p><div className="mt-3 max-h-80 space-y-3 overflow-y-auto rounded-xl border p-4">{configuration.files.flatMap((file) => Array.from({ length: file.page_count }, (_, index) => {
            const page = index + 1, key = `${file.id}:${page}`, blank = blanks.has(key), available = printable.has(key), selected = available && key in lamination, count = lamination[key] ?? 0
            return <div key={key} className="grid gap-3 rounded-lg border border-slate-200 bg-white p-3 sm:grid-cols-[minmax(0,1fr)_13rem] sm:items-center"><div className="flex items-start gap-3"><input id={`guest-bw-laminate-${key}`} type="checkbox" disabled={!available} checked={selected} onChange={(event) => setLamination((current) => { const next = { ...current }; if (event.target.checked) next[key] = Number(copies); else delete next[key]; return next })} className="mt-0.5 size-4 accent-[#315fdc]" /><label htmlFor={`guest-bw-laminate-${key}`} className={`text-sm ${available ? 'text-slate-800' : 'text-slate-400'}`}>{file.original_file_name} — Page {page}{blank ? ' (blank — skipped)' : !available ? ' (analysis unavailable)' : ''}</label></div><div><label htmlFor={`guest-bw-quantity-${key}`} className="text-xs font-semibold text-slate-600">Quantity</label><div className="mt-1 flex items-stretch"><button type="button" onClick={() => changeQuantity(key, -1)} disabled={!available || !selected || count <= 1} aria-label={`Decrease lamination quantity for ${file.original_file_name} page ${page}`} className="size-11 rounded-l-lg border border-slate-300 bg-white text-xl text-[#243b81] disabled:bg-slate-100">−</button><input id={`guest-bw-quantity-${key}`} disabled={!available || !selected} value={selected ? count : ''} onChange={(event) => typeQuantity(key, event.target.value)} inputMode="numeric" aria-label={`Lamination quantity for ${file.original_file_name} page ${page}`} className="min-w-0 flex-1 border-y border-slate-300 bg-white px-2 text-center text-sm font-semibold disabled:bg-slate-100" /><button type="button" onClick={() => changeQuantity(key, 1)} disabled={!available || !selected || count >= Number(copies)} aria-label={`Increase lamination quantity for ${file.original_file_name} page ${page}`} className="size-11 rounded-r-lg border border-slate-300 bg-white text-xl text-[#243b81] disabled:bg-slate-100">+</button></div>{selected ? <input type="hidden" name={`lamination_quantity:${file.id}:${page}`} value={count} /> : null}</div></div>
          }))}</div></fieldset> : null}
        </fieldset>
        {state.message ? <p role="alert" className="rounded-xl bg-red-50 p-4 text-sm text-red-900">{state.message}</p> : null}
      </form>
    </section>
    <div className="mx-auto mt-6 w-full sm:w-[70%]"><button form={formId} disabled={pending} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white disabled:opacity-60">{pending ? 'Calculating authoritative cost…' : 'Save and Review Cost'}</button></div>
  </>
}
