'use client'

import { useActionState } from 'react'
import type { RegisteredCustomerBookBindingConfiguration } from '../../../../../../lib/order/registered-customer-book-binding-configuration'
import { saveGuestBookBindingConfiguration,type GuestBookBindingState } from './actions'

const initial:GuestBookBindingState={status:'idle',message:''}
export function GuestBookBindingForm({configuration}:{configuration:RegisteredCustomerBookBindingConfiguration}){
  const action=saveGuestBookBindingConfiguration.bind(null,configuration.submission_id)
  const [state,formAction,pending]=useActionState(action,initial)
  return <form action={formAction} className="mt-7 space-y-6 rounded-xl border border-[#d8def1] bg-[#edf0ff] p-5 sm:p-7" noValidate>
    <fieldset disabled={pending}><legend className="text-sm font-semibold text-slate-900">Paper Size</legend><div className="mt-3 grid grid-cols-3 gap-2">{(['short','a4','long'] as const).map(value=><label key={value} className="cursor-pointer"><input className="peer sr-only" type="radio" name="paper_size" value={value} defaultChecked={configuration.paper_size===value}/><span className="flex min-h-12 items-center justify-center rounded-lg border border-slate-300 bg-white font-semibold peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc]">{value === 'a4' ? 'A4' : value === 'short' ? 'Short' : 'Long'}</span></label>)}</div>{state.errors?.paper_size?<p className="mt-2 text-sm text-red-700">{state.errors.paper_size}</p>:null}</fieldset>
    <label className="block font-semibold text-[#19285f]">Copies<input name="quantity" inputMode="numeric" defaultValue={configuration.quantity} className="mt-2 min-h-12 w-full max-w-xs rounded-lg border border-slate-300 bg-white px-4 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]"/>{state.errors?.quantity?<span className="mt-2 block text-sm text-red-700">{state.errors.quantity}</span>:null}</label>
    <div className="grid gap-5 sm:grid-cols-2"><label className="block font-semibold text-[#19285f]">Cover title lines<input name="book_title_line_count" inputMode="numeric" defaultValue={configuration.book_title_line_count} className="mt-2 min-h-12 w-full max-w-xs rounded-lg border border-slate-300 bg-white px-4 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]"/>{state.errors?.book_title_line_count?<span className="mt-2 block text-sm text-red-700">{state.errors.book_title_line_count}</span>:null}</label><label className="block font-semibold text-[#19285f]">Names on cover<input name="book_name_count" inputMode="numeric" defaultValue={configuration.book_name_count} className="mt-2 min-h-12 w-full max-w-xs rounded-lg border border-slate-300 bg-white px-4 outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]"/>{state.errors?.book_name_count?<span className="mt-2 block text-sm text-red-700">{state.errors.book_name_count}</span>:null}</label></div>
    {state.message?<p role="alert" className="rounded-xl bg-red-50 p-4 text-sm text-red-900">{state.message}</p>:null}
    <button disabled={pending} className="min-h-12 w-full rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:opacity-60">{pending?'Calculating authoritative cost…':'Save and Review Cost'}</button>
  </form>
}
