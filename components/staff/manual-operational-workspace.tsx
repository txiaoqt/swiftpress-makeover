'use client'
import Link from 'next/link'
import { useId,useRef,useState } from 'react'
import { useRouter } from 'next/navigation'
import { ManualFileIntake } from './manual-file-intake'
import { ManualConfigurationForm } from './manual-configuration-form'
import { ManualConfigurationReview } from './manual-configuration-review'
import { ManualCostSummary,ManualPaymentConfirmation } from './manual-payment-confirmation'
import type { ManualDraft } from '../../lib/staff/manual-drafts'
import { manualUuid,type ManualFileState,type ManualConfiguration,type ManualDocumentPage,type ManualCost,type ManualPaymentReview } from '../../lib/staff/manual-contract'
import { manualAnalysisComplete,manualFilesValidated,manualFileStateKey,manualWorkflowSteps,type ManualWorkflowStage } from '../../lib/staff/manual-workflow'
import { readManualConfigurationAction,requestManualAnalysisAction,lockManualQuoteAction,readManualPaymentAction,closeManualDraftAction } from '../../app/staff/orders/create-manual/operational-actions'

const button='min-h-11 rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50'
const primary='min-h-11 rounded-lg bg-[#315fdc] px-5 py-2.5 font-semibold text-white focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50'
const analysisLabels:Record<string,string>={queued:'Queued for analysis',processing:'Analysis in progress',completed:'Analysis complete',failed:'Analysis could not be completed'}

export function ManualOperationalWorkspace({draft,files,initialCost,initialReview}:{draft:ManualDraft;files:ManualFileState[];initialCost:ManualCost|null;initialReview:ManualPaymentReview|null}) {
  const router=useRouter(),inFlight=useRef(false)
  const leaveDialog=useRef<HTMLDialogElement>(null),leaveTitle=useId(),leaveDescription=useId()
  const photo=draft.serviceCode==='photo_print'
  const [fileRead,setFileRead]=useState({source:files,value:files})
  const currentFiles=fileRead.source===files?fileRead.value:files
  const setFiles=(value:ManualFileState[])=>setFileRead({source:files,value})
  const [costRead,setCostRead]=useState({source:initialCost,value:initialCost})
  const cost=costRead.source===initialCost?costRead.value:initialCost
  const setCost=(value:ManualCost)=>setCostRead({source:initialCost,value})
  const [reviewRead,setReviewRead]=useState({source:initialReview,value:initialReview})
  const review=reviewRead.source===initialReview?reviewRead.value:initialReview
  const setReview=(value:ManualPaymentReview)=>setReviewRead({source:initialReview,value})
  const [requestedStage,setStage]=useState<ManualWorkflowStage>(!photo&&files.some(file=>file.analysisStatus!==null)?'analysis':'files')
  const [config,setConfig]=useState<{configuration:ManualConfiguration;pages:ManualDocumentPage[]}|null>(null),[busy,setBusy]=useState(false)
  const stateKey=manualFileStateKey(currentFiles)
  const [feedback,setFeedback]=useState({source:stateKey,text:''})
  const message=feedback.source===stateKey?feedback.text:''
  const setMessage=(text:string,source=stateKey)=>setFeedback({source,text})
  const locked=!!draft.configurationLockedAt||!!cost?.locked
  const ready=manualFilesValidated(currentFiles)&&(photo||manualAnalysisComplete(currentFiles))
  const stage:ManualWorkflowStage=locked?'payment':!ready&&(requestedStage==='configuration'||requestedStage==='summary')?(photo?'files':'analysis'):requestedStage
  const steps=manualWorkflowSteps(photo),current=steps.findIndex(step=>step.id===stage)
  async function run(work:()=>Promise<void>){if(inFlight.current||busy)return;inFlight.current=true;setBusy(true);setMessage('');try{await work()}catch(e){setMessage(e instanceof Error?e.message:'This order operation is unavailable.')}finally{inFlight.current=false;setBusy(false)}}
  function back(next:ManualWorkflowStage){if(busy||locked)return;setMessage('');setStage(next)}
  function configure(){void run(async()=>{const r=await readManualConfigurationAction(draft.id);if(!r.ok)throw new Error(r.message);setConfig(r.value);setStage('configuration')})}
  function proceed(){if(photo){configure();return}void run(async()=>{
    const r=await requestManualAnalysisAction(draft.id);if(!r.ok)throw new Error(r.message)
    setFiles(r.value.files);setStage('analysis');setMessage(r.value.notice??'',manualFileStateKey(r.value.files))
  })}
  async function saved(value:ManualCost){
    const r=await readManualConfigurationAction(draft.id)
    if(!r.ok)throw new Error(r.message)
    setCost(value);setConfig(r.value);setMessage('');setStage('summary')
  }
  function lock(){void run(async()=>{
    const r=await lockManualQuoteAction(draft.id);if(!r.ok)throw new Error(r.message)
    setCost(r.value)
    const p=await readManualPaymentAction(draft.id);if(!p.ok)throw new Error(p.message)
    setReview(p.value);setStage('payment')
  })}
  function readPayment(){void run(async()=>{const p=await readManualPaymentAction(draft.id);if(!p.ok)throw new Error(p.message);setReview(p.value)})}
  function close(){void run(async()=>{
    const key='swiftpress:manual-terminal:'+draft.id;let request:string
    try{const stored=window.localStorage.getItem(key);if(stored&&!manualUuid.test(stored))throw new Error();request=stored??crypto.randomUUID();window.localStorage.setItem(key,request)}catch{throw new Error('Draft recovery is unavailable in this browser.')}
    const r=await closeManualDraftAction(draft.id,request);if(!r.ok)throw new Error(r.message)
    try{window.localStorage.removeItem(key)}catch{}leaveDialog.current?.close();router.push('/staff/orders')
  })}
  return <section className="mt-6 space-y-6">
    <nav aria-label="Manual Order breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-slate-600"><Link href="/staff/orders" className="rounded text-blue-700 hover:underline focus-visible:ring-2 focus-visible:ring-blue-700">Orders</Link><span aria-hidden="true">/</span><Link href="/staff/orders/create-manual" className="rounded text-blue-700 hover:underline focus-visible:ring-2 focus-visible:ring-blue-700">Manual Orders</Link><span aria-hidden="true">/</span><span aria-current="page" className="font-semibold text-slate-900">{steps[current].label}</span></nav>
    <ol aria-label="Manual Order progress" className="mx-auto flex max-w-2xl items-start">{steps.map((step,index)=><li key={step.id} aria-current={index===current?'step':undefined} className={index<steps.length-1?'flex min-w-0 flex-1 items-start':'flex items-start'}><div className="flex flex-col items-center gap-2"><span aria-label={step.label+': '+(index<current?'completed':index===current?'current':'upcoming')} className={'flex size-8 shrink-0 items-center justify-center rounded-full text-sm font-bold text-white '+(index===current?'bg-teal-700':index<current?'bg-[#243b81]':'bg-[#c4c9dc]')}>{index+1}</span><span className={'max-w-20 text-center text-xs '+(index===current?'font-bold text-[#19285f]':'text-slate-600')}>{step.label}</span></div>{index<steps.length-1&&<span aria-hidden="true" className={'mt-3.5 h-1 flex-1 '+(index<current?'bg-[#243b81]':'bg-[#c4c9dc]')}/>}</li>)}</ol>
    <div className="rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
      {stage==='files'&&!locked&&<ManualFileIntake key={draft.id} id={draft.id} photo={photo} files={currentFiles} onFilesChanged={setFiles} onProceed={proceed} pending={busy}/>}
      {stage==='analysis'&&!photo&&!locked&&<section aria-labelledby="manual-analysis-heading" className="space-y-5"><h2 id="manual-analysis-heading" className="text-2xl font-bold text-[#19285f]">Analysis</h2><p className="text-sm text-slate-600">Review the document analysis below. Updates appear automatically.</p><ul aria-live="polite" className="divide-y rounded-xl border border-slate-200">{currentFiles.map(file=><li key={file.id} className="space-y-2 p-4"><p className="break-words font-semibold">{file.name}</p><p className="text-sm text-slate-600">Validation: {file.validationStatus==='valid'?'Passed':file.validationStatus==='invalid'?'Failed':'Pending'}</p><p className={'text-sm font-semibold '+(file.analysisStatus==='completed'?'text-emerald-800':file.analysisStatus==='failed'?'text-red-800':'text-amber-900')}>{analysisLabels[file.analysisStatus??'']??'Analysis has not started'}</p>{file.analysisStatus==='completed'&&file.totalPages!==null&&<p className="text-sm text-slate-700">{file.totalPages} {file.totalPages===1?'page':'pages'} detected</p>}{file.message&&<p className="text-sm text-red-800">{file.message}</p>}{file.analysisStatus==='failed'&&<p className="text-sm text-slate-700">Review this file using Back. Ask for assistance if analysis cannot be recovered.</p>}</li>)}</ul>{!manualAnalysisComplete(currentFiles)&&<p className="text-sm text-slate-600">All files must pass validation and complete analysis before Configuration. If a request was interrupted, use Back, check the files, and choose Proceed to reconcile it.</p>}<div className="flex flex-wrap gap-3"><button type="button" disabled={busy} onClick={()=>back('files')} className={button}>Back</button><button type="button" disabled={busy||!manualAnalysisComplete(currentFiles)} onClick={configure} className={primary}>{busy?'Please wait…':'Proceed'}</button></div></section>}
      {stage==='configuration'&&config&&!locked&&<ManualConfigurationForm {...config} onSaved={saved} onBack={()=>back(photo?'files':'analysis')} onPendingChange={setBusy}/>}
      {stage==='summary'&&cost&&!locked&&<section className="space-y-5">{config&&<ManualConfigurationReview configuration={config.configuration}/>}<ManualCostSummary cost={cost}/>{!photo&&<details className="rounded-xl border border-slate-200 p-4"><summary className="cursor-pointer font-semibold text-[#19285f]">File Analysis Results</summary><p className="mt-3 text-sm text-slate-600">Verified status and page counts only. Detailed ink coverage and per-page pricing are not available in this view.</p><ul className="mt-3 space-y-4">{currentFiles.map(file=><li key={file.id}><p className="break-words font-semibold">{file.name}</p><p className="text-sm text-slate-700">Validation: {file.validationStatus==='valid'?'Passed':file.validationStatus}. {analysisLabels[file.analysisStatus??'']??'Analysis has not started'}{file.analysisStatus==='completed'&&file.totalPages!==null?' · '+file.totalPages+' pages':''}</p>{file.analysisStatus==='completed'&&config?.pages.some(page=>page.file_id===file.id)&&<ul className="mt-2 text-sm text-slate-600">{config.pages.filter(page=>page.file_id===file.id).map(page=><li key={page.page_number}>Page {page.page_number}: {page.is_blank?'Blank':'Printable content'}</li>)}</ul>}</li>)}</ul></details>}<div className="flex flex-wrap gap-3"><button type="button" disabled={busy} onClick={configure} className={button}>Back</button><button type="button" disabled={busy||!ready} onClick={lock} className={primary}>{busy?'Please wait…':'Lock & Proceed'}</button></div></section>}
      {stage==='payment'&&review?.state==='awaiting_payment'&&cost&&<ManualPaymentConfirmation review={review} cost={cost}/>}
      {stage==='payment'&&review?.state==='confirmed'&&<p>This Manual Order is confirmed. <Link href={'/staff/orders/'+review.orderId} className="font-semibold text-blue-700 underline">Open the canonical order</Link>.</p>}
      {stage==='payment'&&!review&&<section className="space-y-4"><h2 className="text-2xl font-bold text-[#19285f]">Payment</h2><p className="text-sm text-slate-700">The quotation is locked. Load the payment review to continue; configuration can no longer be edited.</p><button type="button" disabled={busy} className={button} onClick={readPayment}>Load payment review</button></section>}
    </div>
    <p role="status" aria-live="polite" className="text-sm text-slate-700">{busy?'Please wait…':message}</p>
    <aside className="rounded-xl border border-slate-200 bg-slate-50 p-5"><p className="text-sm text-slate-600">Your draft remains saved after refresh or browser closure. Choose Leave only to permanently abandon this unpaid order.</p><button type="button" disabled={busy} onClick={()=>leaveDialog.current?.showModal()} className={button+' mt-4 text-red-800'}>Leave</button></aside>
    <dialog ref={leaveDialog} aria-labelledby={leaveTitle} aria-describedby={leaveDescription} onCancel={event=>{if(busy)event.preventDefault()}} className="m-auto w-[min(92vw,28rem)] rounded-2xl border border-slate-200 bg-white p-0 shadow-xl backdrop:bg-slate-950/40">
      <div className="p-6 sm:p-7"><h2 id={leaveTitle} className="text-2xl font-bold text-[#19285f]">Leave this order?</h2><p id={leaveDescription} className="mt-3 text-sm leading-6 text-slate-700">This unpaid order will be permanently abandoned. It cannot be reopened or resumed.</p>{message&&<p role="alert" className="mt-4 text-sm font-semibold text-red-700">{message}</p>}<div className="mt-6 flex justify-end gap-3"><button type="button" disabled={busy} onClick={()=>leaveDialog.current?.close()} className={button}>STAY</button><button type="button" disabled={busy} onClick={close} className="min-h-11 rounded-lg bg-red-700 px-4 py-2 font-semibold text-white focus-visible:ring-2 focus-visible:ring-red-700 disabled:opacity-60">LEAVE</button></div></div>
    </dialog>
  </section>
}
