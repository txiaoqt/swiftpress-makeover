'use client'
import { useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import type { FinancialState } from '../../lib/payments/mr08-financial-state'
import { closeOrder,collectCounterBalance,resolveProviderAttempt,refreshOrderSettlement } from '../../lib/payments/mr08-actions'
import { startPayMongoCheckout } from '../../app/order/draft/[submissionId]/payment/actions'
import { StatusNotice } from '../ui/status-notice'
import { settlementRefreshMessage } from '../../lib/payments/financial-display'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
const button='min-h-11 rounded-lg bg-[#315fdc] px-4 py-2 font-semibold text-white disabled:opacity-60'
export function FinancialActions({state,role,onRecorded}: {state:FinancialState;role:'customer'|'branch_admin'|'super_admin';onRecorded?:()=>Promise<void>}) {
 const router=useRouter(),lock=useRef(false),requestId=useRef<string|null>(null)
 const [pending,setPending]=useState(false),[message,setMessage]=useState(''),[failed,setFailed]=useState(false)
 async function perform(task:()=>Promise<{ok:boolean;message:string}>) {
  if(lock.current)return
  lock.current=true;setPending(true);setMessage('')
  try{const result=await task();setMessage(result.message);setFailed(!result.ok);if(result.ok){if(onRecorded)await onRecorded();else router.refresh()}}
  catch{setFailed(true);setMessage('This operation is temporarily unavailable. Refresh before trying again.')}
  finally{lock.current=false;setPending(false)}
 }
 async function pay() {
  await perform(async()=>{const result=await startPayMongoCheckout(state.submission_id)
   if(result.status==='success'){window.location.assign(result.checkoutUrl);return {ok:true,message:'Opening secure GCash checkout.'}}
   return {ok:false,message:result.message}})
 }
 if (!state.order_id) return null
 const orderId=state.order_id
 return <section className="mt-4 space-y-4" aria-busy={pending}>
  {role==='customer' && !state.closed_at ? <div className="pt-2"><button type="button" className="min-h-11 rounded-lg border border-slate-300 px-3 py-2 text-sm font-medium text-[#315fdc] disabled:opacity-60" disabled={pending} onClick={()=>void perform(async()=>{const result=await refreshOrderSettlement(orderId);return result.ok?{ok:true,message:settlementRefreshMessage(state,result.state)}:{ok:false,message:result.message}})}>{pending?'Checking settlement...':'Refresh settlement status'}</button></div>:null}
  {role==='customer' && state.balance_due && !state.collection_blocked ? <button type="button" className={button} disabled={pending} onClick={()=>void pay()}>Pay remaining balance with online GCash</button>:null}
  {role==='branch_admin' && state.balance_due && !state.collection_blocked ? <form onSubmit={e=>{e.preventDefault();const data=new FormData(e.currentTarget);const method=data.get('method');if(method!=='cash'&&method!=='gcash_counter')return
   requestId.current??=crypto.randomUUID();void perform(()=>collectCounterBalance(orderId,method,requestId.current!))}} className="rounded-xl border border-slate-200 p-4">
   <h3 className="font-bold text-[#19285f]">Collect complete remaining balance</h3><p className="mt-1 text-sm text-slate-600">Remaining balance: {formatPhp(state.remaining_centavos/100)}. Confirm only after receiving this full amount at the assigned branch.</p>
   <label className="mt-3 block text-sm font-semibold">Received payment method<select name="method" required className="ml-3 rounded-lg border border-slate-300 p-2"><option value="cash">Cash</option><option value="gcash_counter">Counter GCash</option></select></label>
   <label className="mt-3 flex gap-2 text-sm"><input type="checkbox" required/>I have physically received the complete remaining balance.</label>
   <button className={button+' mt-3'} disabled={pending||state.unsafe_attempts}>Record received balance</button>
  </form>:null}
  {role!=='customer' && !state.closed_at ? <>
   {state.attempts.filter(a=>!a.resolved).map(a=><details key={a.id} className="rounded-xl border border-amber-300 p-4"><summary className="cursor-pointer font-semibold text-amber-950">Resolve earlier PayMongo attempt ({a.status})</summary>
    <p className="mt-2 break-all text-sm">Checkout: {a.checkout_session_id??'Attachment unconfirmed'}</p><p className="mt-2 text-sm text-slate-600">The latest Payment Intent, local expiry, or a closed browser is insufficient. Obtain documented PayMongo resolution proving every attempt in this session is incapable of further collection.</p>
    <form className="mt-3 space-y-3" onSubmit={e=>{e.preventDefault();const data=new FormData(e.currentTarget);void perform(()=>resolveProviderAttempt(orderId,a.id,String(data.get('reference')??''),data.get('confirmed')==='on'))}}>
     <label className="block text-sm font-semibold">Resolution evidence reference<input name="reference" required maxLength={500} className="mt-1 block w-full rounded-lg border border-slate-300 p-2"/></label>
     <label className="flex gap-2 text-sm"><input name="confirmed" type="checkbox" required/>Documented evidence proves every earlier attempt is incapable of further collection.</label>
     <button disabled={pending || !a.checkout_session_id} className={button}>Record documented resolution</button>
    </form></details>)}
   {state.order_status!=='completed' ? <details className="rounded-xl border border-red-200 p-4"><summary className="cursor-pointer font-semibold text-red-950">Permanently close order</summary>
    <p className="mt-2 text-sm text-slate-600">Closure is permanent and is authorized by your own business judgment. Stop physical production safely. Existing receipts remain recorded; closure does not issue a refund.</p>
    <form className="mt-3 space-y-3" onSubmit={e=>{e.preventDefault();const data=new FormData(e.currentTarget);void perform(()=>closeOrder(orderId,String(data.get('reason')??''),data.get('safeStop')==='on'))}}>
     <label className="block text-sm font-semibold">Closure reason<textarea name="reason" required maxLength={500} rows={3} className="mt-1 block w-full rounded-lg border border-slate-300 p-2"/></label>
     {state.order_status==='processing'?<label className="flex gap-2 text-sm"><input name="safeStop" type="checkbox" required/>I have physically stopped production safely and verified that staff will not continue this order.</label>:null}
     <label className="flex gap-2 text-sm"><input type="checkbox" required/>I authorize permanent closure of this unreleased order.</label>
     <button className={button+' bg-red-800'} disabled={pending||state.unsafe_attempts}>Permanently close order</button>
    </form></details>:null}
  </>:null}
  {message?<StatusNotice tone={failed?'error':'info'} role="status">{message}</StatusNotice>:null}
 </section>
}
