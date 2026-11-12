'use client'
import { useRef,useState } from 'react'
import { useRouter } from 'next/navigation'
import { confirmManualPaymentAction,readManualPaymentAction } from '../../app/staff/orders/create-manual/operational-actions'
import { manualUuid,type ManualCost,type ManualPaymentReview } from '../../lib/staff/manual-contract'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'

export function ManualCostSummary({cost}:{cost:ManualCost}) {
  return <section aria-label="Authoritative Cost Summary" className="rounded-xl border border-slate-200 bg-slate-50/60 p-5"><h2 className="text-lg font-bold text-[#111C3C]">{cost.locked?'Locked Cost Summary':'Cost Summary'}</h2><dl className="mt-4 divide-y divide-slate-200">{cost.items.map(row=><div key={row.id} className="flex justify-between gap-4 py-3 text-sm text-[#111C3C]"><dt>{row.description} × {row.quantity}</dt><dd className="shrink-0 font-semibold">{formatPhp(row.amount)}</dd></div>)}<div className="flex justify-between gap-4 pt-4 font-bold text-[#202D70]"><dt>Full amount</dt><dd>{formatPhp(cost.total)}</dd></div></dl></section>
}
export function ManualPaymentConfirmation({review,cost}:{review:Extract<ManualPaymentReview,{state:'awaiting_payment'}>;cost:ManualCost}) {
  const router=useRouter(),inFlight=useRef(false)
  // No approved Manual-counter capability read is available to enable GCash.
  const method='cash' as const
  const [verified,setVerified]=useState(false),[busy,setBusy]=useState(false),[message,setMessage]=useState(''),[uncertain,setUncertain]=useState(false)
  const consistent=cost.locked&&Number(review.amount)===cost.total
  const key=`swiftpress:manual-counter:${review.submissionId}:${review.fingerprint}`
  async function reconcile(){if(inFlight.current)return;inFlight.current=true;setBusy(true);try{const r=await readManualPaymentAction(review.submissionId);if(!r.ok)throw new Error(r.message);if(r.value.state==='confirmed'){router.push(`/staff/orders/create-manual/${review.submissionId}`);router.refresh();return}if(r.value.fingerprint!==review.fingerprint)throw new Error('Locked quote changed. Refresh this workspace.');setUncertain(false);setMessage('No confirmed receipt was found. Review the payment evidence and retry with the same request identity.')}catch(e){setMessage(e instanceof Error?e.message:'Confirmation state unavailable.')}finally{inFlight.current=false;setBusy(false)}}
  async function confirm(){
    if(inFlight.current||!verified||uncertain||!consistent)return
    let request:string
    try{const saved=window.localStorage.getItem(key);if(saved&&!manualUuid.test(saved))throw new Error();request=saved??crypto.randomUUID();window.localStorage.setItem(key,request)}catch{setMessage('Durable confirmation recovery is unavailable in this browser.');return}
    inFlight.current=true;setBusy(true);setMessage('')
    try{const r=await confirmManualPaymentAction(review.submissionId,request,method,verified,review.fingerprint);if(!r.ok)throw new Error(r.message);try{window.localStorage.removeItem(key)}catch{}router.push(`/staff/orders/create-manual/${review.submissionId}`);router.refresh()}catch(e){setUncertain(true);setMessage(e instanceof Error?e.message:'Confirmation outcome is uncertain. Reconcile before retrying.')}finally{inFlight.current=false;setBusy(false)}
  }
  return <section className="space-y-6" aria-labelledby="manual-payment-heading"><div><h2 id="manual-payment-heading" className="text-xl font-bold text-[#111C3C]">Payment</h2><p className="mt-1 text-sm text-[#767F90]">Review the locked quotation and confirm the payment received at the counter.</p></div><ManualCostSummary cost={cost}/>{!consistent&&<p role="alert" className="text-red-800">The locked quote and payment review disagree. Refresh before accepting payment.</p>}
    <fieldset disabled={busy||uncertain||!consistent} className="space-y-3"><legend className="font-semibold">Counter payment method</legend><label className="flex min-h-12 items-center gap-3 rounded-lg border p-4"><input type="radio" name="manual-counter-method" value="cash" checked={method==='cash'} readOnly/>Cash</label><label className="flex min-h-12 items-center gap-3 rounded-lg border p-4 text-slate-500"><input type="radio" name="manual-counter-method" value="gcash_counter" checked={false} disabled readOnly/>GCash at Counter</label><p className="text-sm text-slate-600">GCash at Counter is currently unavailable.</p></fieldset>
    <div className="border-t border-slate-200 pt-7"><label className={`flex cursor-pointer items-start gap-3 rounded-xl border p-5 text-sm leading-6 focus-within:ring-2 focus-within:ring-blue-700 ${verified?'border-blue-600 bg-blue-100 font-bold text-blue-900':'border-blue-100 bg-blue-50/40 font-light text-slate-700'}`}><input type="checkbox" checked={verified} disabled={busy||uncertain} onChange={e=>setVerified(e.target.checked)} className="mt-1 size-5 shrink-0 accent-blue-700"/>I confirm the full payment has been received and verified.</label></div>
    <div className="flex flex-wrap gap-3"><button type="button" onClick={()=>void confirm()} disabled={busy||uncertain||!verified||!cost.locked} className="min-h-12 rounded-xl bg-blue-700 px-5 font-bold text-white focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50">{busy?'Confirming…':'Confirm Payment & Submit Order'}</button><button type="button" onClick={()=>void reconcile()} disabled={busy} className="min-h-12 rounded-xl border border-slate-300 px-5 font-semibold focus-visible:ring-2 focus-visible:ring-blue-700">Check Confirmation Status</button></div><p role="status" aria-live="polite" className="text-sm text-slate-700">{message}</p>
  </section>
}
