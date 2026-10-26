'use client'
import { useId,useRef,useState } from 'react'
import { useRouter } from 'next/navigation'
import { ManualFileIntake } from './manual-file-intake'
import { ManualConfigurationForm } from './manual-configuration-form'
import { ManualConfigurationReview } from './manual-configuration-review'
import { ManualCostSummary,ManualPaymentConfirmation } from './manual-payment-confirmation'
import type { ManualDraft } from '../../lib/staff/manual-drafts'
import { manualUuid,type ManualFileState,type ManualConfiguration,type ManualDocumentPage,type ManualCost,type ManualPaymentReview } from '../../lib/staff/manual-contract'
import { readManualConfigurationAction,readManualCostAction,lockManualQuoteAction,readManualPaymentAction,closeManualDraftAction } from '../../app/staff/orders/create-manual/operational-actions'

const button='min-h-11 rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50'
export function ManualOperationalWorkspace({draft,files,initialCost,initialReview}:{draft:ManualDraft;files:ManualFileState[];initialCost:ManualCost|null;initialReview:ManualPaymentReview|null}) {
  const router=useRouter(),inFlight=useRef(false)
  const leaveDialog=useRef<HTMLDialogElement>(null),leaveTitle=useId(),leaveDescription=useId()
  const [stage,setStage]=useState<'files'|'configuration'|'summary'|'payment'>(draft.configurationLockedAt?'payment':'files'),[config,setConfig]=useState<{configuration:ManualConfiguration;pages:ManualDocumentPage[]}|null>(null),[cost,setCost]=useState(initialCost),[review,setReview]=useState(initialReview),[busy,setBusy]=useState(false),[message,setMessage]=useState('')
  const locked=!!draft.configurationLockedAt||!!cost?.locked
  async function run(work:()=>Promise<void>){if(inFlight.current)return;inFlight.current=true;setBusy(true);setMessage('');try{await work()}catch(e){setMessage(e instanceof Error?e.message:'Manual operation unavailable.')}finally{inFlight.current=false;setBusy(false)}}
  function configure(){void run(async()=>{const r=await readManualConfigurationAction(draft.id);if(!r.ok)throw new Error(r.message);setConfig(r.value);setStage('configuration')})}
  function summary(){void run(async()=>{const [r,c]=await Promise.all([readManualCostAction(draft.id),readManualConfigurationAction(draft.id)]);if(!r.ok)throw new Error(r.message);if(!c.ok)throw new Error(c.message);setCost(r.value);setConfig(c.value);setStage('summary')})}
  function payment(){void run(async()=>{const [r,c]=await Promise.all([readManualPaymentAction(draft.id),readManualCostAction(draft.id)]);if(!r.ok)throw new Error(r.message);if(!c.ok)throw new Error(c.message);if(r.value.state==='confirmed'){router.push(`/staff/orders/${r.value.orderId}`);return}setReview(r.value);setCost(c.value);setStage('payment')})}
  function close(){void run(async()=>{
    const key=`swiftpress:manual-terminal:${draft.id}`;let request:string
    try{const saved=window.localStorage.getItem(key);if(saved&&!manualUuid.test(saved))throw new Error();request=saved??crypto.randomUUID();window.localStorage.setItem(key,request)}catch{throw new Error('Durable terminal-request recovery is unavailable.')}
    const r=await closeManualDraftAction(draft.id,request);if(!r.ok)throw new Error(r.message)
    try{window.localStorage.removeItem(key)}catch{}leaveDialog.current?.close();router.push('/staff/orders')
  })}
  return <section className="mt-6 space-y-6">
    <nav aria-label="Manual Order workflow" className="flex flex-wrap gap-3"><button type="button" disabled={busy||locked} onClick={()=>setStage('files')} className={button}>File intake</button><button type="button" disabled={busy||locked} onClick={configure} className={button}>Configure</button><button type="button" disabled={busy} onClick={summary} className={button}>Cost Summary</button><button type="button" disabled={busy||!locked} onClick={payment} className={button}>Payment &amp; Confirmation</button></nav>
    <div className="rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
      {stage==='files'&&!locked&&<ManualFileIntake key={draft.id} id={draft.id} photo={draft.serviceCode==='photo_print'} initialFiles={files}/>}
      {stage==='configuration'&&config&&!locked&&<ManualConfigurationForm {...config} onSaved={value=>{setCost(value);setStage('summary')}}/>}
      {stage==='summary'&&cost&&<>{config&&<ManualConfigurationReview configuration={config.configuration}/>}<ManualCostSummary cost={cost}/>{!cost.locked&&<button type="button" disabled={busy} className={`${button} mt-5`} onClick={()=>void run(async()=>{const r=await lockManualQuoteAction(draft.id);if(!r.ok)throw new Error(r.message);setCost(r.value);const p=await readManualPaymentAction(draft.id);if(!p.ok)throw new Error(p.message);setReview(p.value);setStage('payment')})}>Lock quotation &amp; continue</button>}</>}
      {stage==='payment'&&review?.state==='awaiting_payment'&&cost&&<ManualPaymentConfirmation review={review} cost={cost}/>}
      {stage==='payment'&&review?.state==='confirmed'&&<p>This Manual Order is confirmed. <a href={`/staff/orders/${review.orderId}`} className="font-semibold text-blue-700 underline">Open the canonical order</a>.</p>}
    </div>
    <p role="status" aria-live="polite" className="text-sm text-slate-700">{busy?'Reading protected state…':message}</p>
    <aside className="rounded-xl border border-slate-200 bg-slate-50 p-5"><p className="text-sm text-slate-600">Refresh or browser closure preserves active work. Confirming LEAVE permanently abandons an eligible unpaid order and closes temporary upload access. Managed files remain subject to the shared lifecycle safety checks.</p><button type="button" disabled={busy} onClick={()=>leaveDialog.current?.showModal()} className={`${button} mt-4 text-red-800`}>Leave</button></aside>
    <dialog ref={leaveDialog} aria-labelledby={leaveTitle} aria-describedby={leaveDescription} onCancel={event=>{if(busy)event.preventDefault()}} className="m-auto w-[min(92vw,28rem)] rounded-2xl border border-slate-200 bg-white p-0 shadow-xl backdrop:bg-slate-950/40">
      <div className="p-6 sm:p-7"><h2 id={leaveTitle} className="text-2xl font-bold text-[#19285f]">Leave this order?</h2><p id={leaveDescription} className="mt-3 text-sm leading-6 text-slate-700">This unpaid order will be permanently abandoned. It cannot be reopened or resumed.</p>{message&&<p role="alert" className="mt-4 text-sm font-semibold text-red-700">{message}</p>}<div className="mt-6 flex justify-end gap-3"><button type="button" disabled={busy} onClick={()=>leaveDialog.current?.close()} className={button}>STAY</button><button type="button" disabled={busy} onClick={close} className="min-h-11 rounded-lg bg-red-700 px-4 py-2 font-semibold text-white focus-visible:ring-2 focus-visible:ring-red-700 disabled:opacity-60">LEAVE</button></div></div>
    </dialog>
  </section>
}
