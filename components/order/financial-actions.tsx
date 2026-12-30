'use client'
import { PaymentSandbox,useSimulationMode } from './payment-sandbox'
import { useRef, useState } from 'react'
import { useRouter } from '@/web/nav'
import type { FinancialState } from '../../lib/payments/mr08-financial-state'
import { closeOrder,collectCounterBalance,resolveProviderAttempt,refreshOrderSettlement } from '../../lib/payments/mr08-actions'
import { startPayMongoCheckout } from '../../app/order/draft/[submissionId]/payment/actions'
import { StatusNotice } from '../ui/status-notice'
import { settlementRefreshMessage } from '../../lib/payments/financial-display'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
const button='min-h-11 rounded-lg bg-[#315fdc] px-4 py-2 font-semibold text-white disabled:opacity-60'
export function FinancialActions({state,role,onRecorded,onState}: {state:FinancialState;role:'customer'|'branch_admin'|'super_admin';onRecorded?:()=>Promise<void>;onState?:(state:FinancialState)=>void}) {
 const simulation=useSimulationMode()
 const router=useRouter(),lock=useRef(false),requestId=useRef<string|null>(null)
 const [pending,setPending]=useState(false),[message,setMessage]=useState(''),[failed,setFailed]=useState(false)
 async function perform(task:()=>Promise<{ok:boolean;message:string;state?:FinancialState|null}>) {
  if(lock.current)return
  lock.current=true;setPending(true);setMessage('')
  try{const result=await task();setMessage(result.message);setFailed(!result.ok);if(result.state)onState?.(result.state);if(result.ok){if(onRecorded)await onRecorded();else router.refresh()}}
  catch{setFailed(true);setMessage('The action could not be verified. Please check the order before trying again.')}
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
  {role==='customer' && state.balance_due && !state.collection_blocked ? simulation===true ? <PaymentSandbox submissionId={state.submission_id} label="Pay remaining balance with online GCash" amount={state.remaining_centavos} kind="balance" disabled={pending}/> : <button type="button" className={button} disabled={pending||simulation===null} onClick={()=>void pay()}>Pay remaining balance with online GCash</button>:null}
  {role==='branch_admin' && state.balance_due && state.order_status==='ready_for_claiming' && !state.settled && !state.collection_blocked && state.deposit_paid_centavos===state.deposit_centavos && state.deposit_centavos>0 ? <form onSubmit={e=>{e.preventDefault();const data=new FormData(e.currentTarget);const method=data.get('method');if(method!=='cash'&&method!=='gcash_counter')return
   requestId.current??=crypto.randomUUID();void perform(()=>collectCounterBalance(orderId,method,requestId.current!))}} className="rounded-xl border border-slate-200 p-4">
   <h3 className="font-bold text-[#19285f]">Collect Remaining Balance</h3><p className="mt-1 text-sm text-slate-600">Remaining Balance: {formatPhp(state.remaining_centavos/100)}. Confirm only after receiving this full amount at the assigned branch.</p>
   <label className="mt-3 block text-sm font-semibold">Payment Method<select name="method" required className="order-select mt-2 block min-h-11 w-full rounded-lg border border-slate-300 p-2 sm:ml-3 sm:mt-0 sm:inline-block sm:w-auto sm:max-w-[calc(100%-0.75rem)]"><option value="cash">Cash</option><option value="gcash_counter">Counter GCash</option></select></label>
   <label className="mt-3 flex gap-2 text-sm"><input type="checkbox" required/>I have received the full remaining payment.</label>
   <button className={button+' mt-3'} disabled={pending}>{pending?'Recording payment...':'Record Received Balance'}</button>
  </form>:null}
  {role==='branch_admin' && state.balance_due && !state.collection_blocked && state.deposit_paid_centavos!==state.deposit_centavos ? <p role="status" className="text-sm text-slate-600">Balance collection is unavailable. Please check this order with the financial administrator.</p>:null}
  {role!=='customer' && !state.closed_at ? <>
   {role==='super_admin' ? state.attempts.filter(a=>!a.resolved).map(a=><details key={a.id} className="rounded-xl border border-amber-300 p-4"><summary className="order-disclosure cursor-pointer font-semibold text-amber-950">Resolve earlier PayMongo attempt ({a.status})</summary>
    <p className="mt-2 break-all text-sm">Checkout: {a.checkout_session_id??'Attachment unconfirmed'}</p><p className="mt-2 text-sm text-slate-600">The latest Payment Intent, local expiry, or a closed browser is insufficient. Obtain documented PayMongo resolution proving every attempt in this session is incapable of further collection.</p>
    <form className="mt-3 space-y-3" onSubmit={e=>{e.preventDefault();const data=new FormData(e.currentTarget);void perform(()=>resolveProviderAttempt(orderId,a.id,String(data.get('reference')??''),data.get('confirmed')==='on'))}}>
     <label className="block text-sm font-semibold">Resolution evidence reference<input name="reference" required maxLength={500} className="mt-1 block w-full rounded-lg border border-slate-300 p-2"/></label>
     <label className="flex gap-2 text-sm"><input name="confirmed" type="checkbox" required/>Documented evidence proves every earlier attempt is incapable of further collection.</label>
     <button disabled={pending || !a.checkout_session_id} className={button}>Record documented resolution</button>
    </form></details>):null}
   {state.bulk_eligible === true && ['confirmed','processing'].includes(state.order_status??'') ? <details className="rounded-xl border border-red-200 p-4"><summary className="order-disclosure cursor-pointer font-semibold text-red-950">Cancel Order</summary>
   {role==='branch_admin' && state.unsafe_attempts ? <p className="text-sm text-slate-600">Order cancellation is currently unavailable. Contact the financial administrator if cancellation is needed.</p>:null}
    <p className="mt-2 text-sm text-slate-600">This order will be cancelled and cannot be fulfilled, claimed, or reopened. Existing verified payments will remain in the financial record. Cancellation does not automatically issue a refund.</p>
    <form className="mt-3 space-y-3" onSubmit={e=>{e.preventDefault();const data=new FormData(e.currentTarget);void perform(()=>closeOrder(orderId,String(data.get('reason')??''),data.get('safeStop')==='on'))}}>
     <label className="block text-sm font-semibold">Cancellation Reason<textarea name="reason" required maxLength={500} rows={3} className="mt-1 block w-full rounded-lg border border-slate-300 p-2"/></label>
     {state.order_status==='processing'?<label className="flex gap-2 text-sm"><input name="safeStop" type="checkbox" required/>I have physically stopped production safely and verified that staff will not continue this order.</label>:null}
     <label className="flex gap-2 text-sm"><input type="checkbox" required/>I confirm irreversible cancellation of this order.</label>
     <button className={button+' bg-red-800'} disabled={pending||state.unsafe_attempts}>Confirm Order Cancellation</button>
    </form></details>:null}
  </>:null}
  {message?<StatusNotice tone={failed?'error':'info'} role="status">{message}</StatusNotice>:null}
 </section>
}
