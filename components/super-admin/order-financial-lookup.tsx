'use client'
import { useRef, useState } from 'react'
import type { FinancialState } from '../../lib/payments/mr08-financial-state'
import { readSuperAdminOrderFinancialState } from '../../lib/payments/mr08-actions'
import { FinancialSummary } from '../order/financial-summary'
import { FinancialActions } from '../order/financial-actions'
export function OrderFinancialLookup() {
 const referenceRef=useRef('')
 const [state,setState]=useState<FinancialState|null>(null),[pending,setPending]=useState(false),[message,setMessage]=useState('')
 return <section className="rounded-xl border border-slate-200 bg-white p-5"><h2 className="text-lg font-bold text-[#19285f]">Order settlement and cancellation</h2><p className="mt-2 text-sm text-slate-600">Look up an original order reference to review verified receipts or cancel an eligible Confirmed or Processing order.</p>
  <form className="mt-4 flex flex-wrap gap-3" onSubmit={async e=>{e.preventDefault();if(pending)return;const reference=String(new FormData(e.currentTarget).get('reference')??'');referenceRef.current=reference;setPending(true);setState(null);setMessage('');
   try{const result=await readSuperAdminOrderFinancialState(reference);setState(result.state);setMessage(result.message)}catch{setMessage('Order monitoring is temporarily unavailable.')}finally{setPending(false)}}}>
   <label className="flex-1 text-sm font-semibold">Original order reference<input name="reference" required maxLength={100} className="mt-1 block min-h-11 w-full rounded-lg border border-slate-300 p-2"/></label>
   <button disabled={pending} className="self-end rounded-lg bg-[#315fdc] px-4 py-3 font-semibold text-white disabled:opacity-60">{pending?'Loading...':'View order'}</button>
  </form>
  {message?<p role="status" className="mt-3 text-sm text-slate-700">{message}</p>:null}
  {state?<><FinancialSummary state={state}/><FinancialActions state={state} role="super_admin" onRecorded={async()=>{const result=await readSuperAdminOrderFinancialState(referenceRef.current);setState(result.state);setMessage(result.message)}}/></>:null}
 </section>
}
