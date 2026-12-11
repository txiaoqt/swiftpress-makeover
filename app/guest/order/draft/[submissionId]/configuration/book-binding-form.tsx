'use client'

import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { bookSelection } from '@/lib/order/configuration-save'
import { useUnifiedOrder } from '../../../../../../components/order/unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'

import { useActionState, useState } from 'react'
import { useRouter } from 'next/navigation'
import type { RegisteredCustomerBookBindingConfiguration } from '../../../../../../lib/order/registered-customer-book-binding-configuration'
import { saveGuestBookBindingConfiguration, saveGuestBookBindingConfigurationInline,type GuestBookBindingState } from './actions'

const initial:GuestBookBindingState={status:'idle',message:''}
export function GuestBookBindingForm({configuration}:{configuration:RegisteredCustomerBookBindingConfiguration}){
  const unified=useUnifiedOrder()
  const router = useRouter()
  async function saveInline(previous: GuestBookBindingState, formData: FormData): Promise<GuestBookBindingState> {
    if (!saveState.needsSave) return initial
    if (!unified) return saveGuestBookBindingConfiguration(configuration.submission_id, previous, formData)
    unified.start()
    try {
      const result = await saveGuestBookBindingConfigurationInline(configuration.submission_id, formData)
      if (result.status === 'session-ended') { router.replace('/guest/session-ended'); return initial }
      if (result.status === 'accepted') { saveState.markSaved(); unified.saved(); return initial }
      return result
    } finally { unified.finish() }
  }
  const action=saveInline
  const [state,formAction,pending]=useActionState(action,initial)
  const [copies,setCopies]=useState(unified?.preferences.copies ?? initialQuantity(configuration.quantity))
  const [titleLines,setTitleLines]=useState(unified?.preferences.titleLines ?? String(configuration.book_title_line_count))
  const [namesOnCover,setNamesOnCover]=useState(unified?.preferences.names ?? String(configuration.book_name_count))
  const [paperSize, setPaperSize] = useState(unified?.preferences.paperSize ?? configuration.paper_size)
  const saveState = useConfigurationSave(configuration.submission_id,
    bookSelection(paperSize, copies, titleLines, namesOnCover),
    bookSelection(configuration.paper_size, configuration.quantity, configuration.book_title_line_count, configuration.book_name_count),
    { confirmedCurrent: unified?.current, invalidate: unified?.current ? unified.invalidate : undefined, reconcile: unified && !unified.current && !unified.frozen ? unified.recheck : undefined })
  const formId=`guest-book-binding-configuration-${configuration.submission_id}`
  function changeCopies(delta:number){const current=Number(copies);const next=String(Number.isSafeInteger(current)?Math.min(2147483647,Math.max(1,current+delta)):1);setCopies(next);unified?.stage?.({copies:next})}
  return <><section className="mt-8 rounded-2xl border border-slate-200 bg-white p-4 shadow-md sm:p-7"><h2 className={unified ? 'sr-only' : 'text-2xl font-bold text-[#19285f]'}>Book Binding Options</h2><form id={formId} action={formAction} className="mt-7 space-y-6 rounded-xl border border-[#d8def1] bg-[#edf0ff] p-5 sm:p-7" noValidate>
    <div className="grid min-w-0 gap-x-8 gap-y-6 sm:grid-cols-2 [&>div]:min-w-0">
      <fieldset disabled={pending} className="min-w-0"><legend className="text-sm font-semibold text-slate-900">Paper Size</legend><div className="mt-3 grid grid-cols-3 gap-2">{(['short','a4','long'] as const).map(value=><label key={value} className="cursor-pointer"><input className="peer sr-only" type="radio" name="paper_size" value={value} checked={paperSize===value} onChange={()=>{setPaperSize(value);unified?.stage?.({paperSize:value})}}/><span className="flex min-h-12 items-center justify-center rounded-lg border border-slate-300 bg-white font-semibold peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc]">{value === 'a4' ? 'A4' : value === 'short' ? 'Short' : 'Long'}</span></label>)}</div>{state.errors?.paper_size?<p className="mt-2 text-sm text-red-700">{state.errors.paper_size}</p>:null}</fieldset>
      <div><label htmlFor="guest-book-binding-copies" className="text-sm font-semibold text-slate-900">Copies</label><div className="mt-3 flex items-center gap-2"><button type="button" onClick={()=>changeCopies(-1)} disabled={pending||Number(copies)<=1} aria-label="Decrease copies" className="flex size-12 shrink-0 items-center justify-center rounded-lg border border-slate-200 bg-white text-2xl font-semibold text-[#243b81] outline-none transition hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50">−</button><PositiveQuantityInput id="guest-book-binding-copies" name="quantity" inputMode="numeric" autoComplete="off" value={copies}  disabled={pending} aria-invalid={Boolean(state.errors?.quantity)} className="min-h-12 min-w-0 flex-1 rounded-lg border border-slate-300 bg-white px-3 text-center font-semibold text-slate-950 outline-none focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 disabled:cursor-not-allowed disabled:opacity-60" onValueChange={value => { setCopies(value); unified?.stage?.({copies:value}) }} /><button type="button" onClick={()=>changeCopies(1)} disabled={pending||Number(copies)>=2147483647} aria-label="Increase copies" className="flex size-12 shrink-0 items-center justify-center rounded-lg border border-slate-200 bg-white text-2xl font-semibold text-[#243b81] outline-none transition hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50">+</button></div>{state.errors?.quantity?<span className="mt-2 block text-sm text-red-700">{state.errors.quantity}</span>:null}</div>
      <div><label htmlFor="guest-book-binding-title-lines" className="text-sm font-semibold text-slate-900">Title Lines on Cover</label><div className="relative mt-3"><input id="guest-book-binding-title-lines" name="book_title_line_count" type="text" inputMode="numeric" autoComplete="off" value={titleLines} onChange={event=>{setTitleLines(event.target.value);unified?.stage?.({titleLines:event.target.value})}} disabled={pending} aria-invalid={Boolean(state.errors?.book_title_line_count)} className="min-h-12 min-w-0 w-full rounded-lg border border-slate-300 bg-white py-2 pl-4 pr-11 text-slate-950 outline-none focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 disabled:cursor-not-allowed disabled:opacity-60"/>{titleLines?<button type="button" onClick={()=>{setTitleLines('');unified?.stage?.({titleLines:''})}} disabled={pending} aria-label="Clear Title Lines on Cover" className="absolute right-2 top-1/2 grid size-8 -translate-y-1/2 cursor-pointer place-items-center rounded-md text-slate-400 outline-none transition hover:bg-slate-100 hover:text-slate-700 focus-visible:ring-2 focus-visible:ring-[#315fdc] disabled:cursor-not-allowed disabled:opacity-50"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" className="size-4" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="m7 7 10 10M17 7 7 17"/></svg></button>:null}</div>{state.errors?.book_title_line_count?<span className="mt-2 block text-sm text-red-700">{state.errors.book_title_line_count}</span>:null}</div>
      <div><label htmlFor="guest-book-binding-names-on-cover" className="text-sm font-semibold text-slate-900">Names on Cover</label><div className="relative mt-3"><input id="guest-book-binding-names-on-cover" name="book_name_count" type="text" inputMode="numeric" autoComplete="off" value={namesOnCover} onChange={event=>{setNamesOnCover(event.target.value);unified?.stage?.({names:event.target.value})}} disabled={pending} aria-invalid={Boolean(state.errors?.book_name_count)} className="min-h-12 min-w-0 w-full rounded-lg border border-slate-300 bg-white py-2 pl-4 pr-11 text-slate-950 outline-none focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 disabled:cursor-not-allowed disabled:opacity-60"/>{namesOnCover?<button type="button" onClick={()=>{setNamesOnCover('');unified?.stage?.({names:''})}} disabled={pending} aria-label="Clear Names on Cover" className="absolute right-2 top-1/2 grid size-8 -translate-y-1/2 cursor-pointer place-items-center rounded-md text-slate-400 outline-none transition hover:bg-slate-100 hover:text-slate-700 focus-visible:ring-2 focus-visible:ring-[#315fdc] disabled:cursor-not-allowed disabled:opacity-50"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" className="size-4" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="m7 7 10 10M17 7 7 17"/></svg></button>:null}</div>{state.errors?.book_name_count?<span className="mt-2 block text-sm text-red-700">{state.errors.book_name_count}</span>:null}</div>
    </div>
    <p className="border-l-4 border-[#315fdc] bg-white/70 px-4 py-3 text-sm leading-6 text-slate-600">SwiftPress uses the cover details when calculating the applicable Book Binding cost.</p>
    {state.message?<p role="alert" className="rounded-xl bg-red-50 p-4 text-sm text-red-900">{state.message}</p>:null}
    {unified ? <button type="submit" disabled={pending || !saveState.needsSave} className="ml-0 mt-5 flex h-9 w-[75%] max-w-[21rem] items-center justify-center rounded-md border border-[#2563eb] bg-white px-4 text-sm font-semibold text-[#2563eb] outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#2563eb] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:h-10">{pending ? 'Saving…' : 'Save'}</button> : <div className="mx-auto w-full sm:w-[70%]"><button disabled={pending || !saveState.needsSave} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:opacity-60">{pending ? 'Calculating authoritative cost…' : 'Save and Review Cost'}</button></div>}
  </form></section></>
}
