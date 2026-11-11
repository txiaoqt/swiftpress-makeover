'use client'
import { useAnalysisDispatchRecovery } from '../../lib/order/use-analysis-dispatch-recovery'
import Link from 'next/link'
import { startTransition,useEffect,useId,useRef,useState } from 'react'
import { useRouter } from 'next/navigation'
import { ManualFileIntake } from './manual-file-intake'
import { ManualConfigurationForm } from './manual-configuration-form'
import { ManualLockedConfigurationReview } from './manual-locked-configuration-review'
import { ManualPaymentConfirmation } from './manual-payment-confirmation'
import type { ManualDraft } from '../../lib/staff/manual-drafts'
import { manualUuid,type ManualFileState,type ManualConfiguration,type ManualDocumentPage,type ManualCost,type ManualPaymentReview,type ManualLockedReview } from '../../lib/staff/manual-contract'
import { manualAnalysisComplete,manualFilesValidated,manualFileStateKey,manualWorkflowSteps,type ManualWorkflowStage } from '../../lib/staff/manual-workflow'
import { readManualFilesAction,readManualConfigurationAction,requestManualAnalysisAction,recoverManualAnalysisAction,lockManualQuoteAction,readManualPaymentAction,readManualLockedConfigurationAction,closeManualDraftAction } from '../../app/staff/orders/create-manual/operational-actions'

const button='min-h-11 rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50'
const analysisLabels:Record<string,string>={queued:'Queued for analysis',processing:'Analysis in progress',completed:'Analysis complete',failed:'Analysis could not be completed'}

export function ManualOperationalWorkspace({draft,files,initialCost,initialReview,initialLockedConfiguration=null}:{draft:ManualDraft;files:ManualFileState[];initialCost:ManualCost|null;initialReview:ManualPaymentReview|null;initialLockedConfiguration?:ManualLockedReview|null}) {
  const router=useRouter(),inFlight=useRef(false)
  const leaveDialog=useRef<HTMLDialogElement>(null),leaveTitle=useId(),leaveDescription=useId()
  const photo=draft.serviceCode==='photo_print'
  const [fileRead,setFileRead]=useState({source:files,value:files})
  const currentFiles=fileRead.source===files?fileRead.value:files
  const setFiles=(value:ManualFileState[])=>setFileRead({source:files,value})
  const [costRead,setCostRead]=useState({source:initialCost,value:initialCost,fileKey:manualFileStateKey(files)})
  const cost=costRead.source===initialCost&&costRead.fileKey===manualFileStateKey(currentFiles)?costRead.value:initialCost
  const setCost=(value:ManualCost)=>setCostRead({source:initialCost,value,fileKey:manualFileStateKey(currentFiles)})
  const [reviewRead,setReviewRead]=useState({source:initialReview,value:initialReview})
  const review=reviewRead.source===initialReview?reviewRead.value:initialReview
  const setReview=(value:ManualPaymentReview)=>setReviewRead({source:initialReview,value})
  const [lockedConfigurationRead,setLockedConfigurationRead]=useState({source:initialLockedConfiguration,value:initialLockedConfiguration})
  const lockedConfiguration=lockedConfigurationRead.source===initialLockedConfiguration?lockedConfigurationRead.value:initialLockedConfiguration
  const [requestedStage,setStage]=useState<ManualWorkflowStage>(draft.configurationLockedAt?'payment':'upload')
  const [config,setConfig]=useState<{configuration:ManualConfiguration;pages:ManualDocumentPage[]}|null>(null),[busy,setBusy]=useState(false)
  const [analysisRequestCycle,setAnalysisRequestCycle]=useState(0)
  const [holdUpload,setHoldUpload]=useState(false)
  const [uploadUncertain,setUploadUncertain]=useState(false)
  const analysisAttempt=useRef(''),analysisInFlight=useRef(false)
  useAnalysisDispatchRecovery(draft.id,
    currentFiles.some(file=>file.analysisStatus==='queued'||file.analysisStatus==='processing'),
    analysisRequestCycle, recoverManualAnalysisAction)
  const stateKey=manualFileStateKey(currentFiles)
  const [feedback,setFeedback]=useState({source:stateKey,text:''})
  const message=feedback.source===stateKey?feedback.text:''
  const setMessage=(text:string,source=stateKey)=>setFeedback({source,text})
  const locked=!!draft.configurationLockedAt||!!cost?.locked
  const ready=manualFilesValidated(currentFiles)&&(photo||manualAnalysisComplete(currentFiles))
  const stage:ManualWorkflowStage=locked?'payment':requestedStage
  const steps=manualWorkflowSteps(photo),current=steps.findIndex(step=>step.id===stage)
  async function run(work:()=>Promise<void>){if(inFlight.current||busy)return;inFlight.current=true;setBusy(true);setMessage('');try{await work()}catch(e){setMessage(e instanceof Error?e.message:'This order operation is unavailable.')}finally{inFlight.current=false;setBusy(false)}}
  function back(next:ManualWorkflowStage){if(busy||locked)return;setMessage('');if(next==='upload')setHoldUpload(true);setStage(next)}
  const configuring=useRef(false)
  useEffect(()=>{
    if(photo||locked||uploadUncertain||!manualFilesValidated(currentFiles)||currentFiles.some(file=>file.analysisStatus==='failed'))return
    const pending=currentFiles.filter(file=>file.analysisStatus===null).map(file=>file.id).sort().join(':')
    if(!pending||analysisAttempt.current===pending||analysisInFlight.current)return
    const key='swiftpress:manual-analysis-pending:'+draft.id
    try {
      if(window.sessionStorage.getItem(key)===pending){queueMicrotask(()=>setMessage('Analysis needs recovery. Check the current files before retrying.'));return}
      window.sessionStorage.setItem(key,pending)
    } catch {queueMicrotask(()=>setMessage('Analysis needs recovery. Browser recovery storage is unavailable.'));return}
    analysisAttempt.current=pending;analysisInFlight.current=true
    startTransition(async()=>{
      try {
        const result=await requestManualAnalysisAction(draft.id)
        if(!result.ok)throw new Error(result.message)
        setFiles(result.value.files);setAnalysisRequestCycle(cycle=>cycle+1)
        if(!result.value.files.some(file=>file.analysisStatus===null))try{window.sessionStorage.removeItem(key)}catch{}
        setMessage(result.value.notice??'',manualFileStateKey(result.value.files))
      } catch(error){setMessage(error instanceof Error?`Analysis needs recovery: ${error.message}`:'Analysis needs recovery.')}
      finally{analysisInFlight.current=false}
    })
    // The protected request is idempotent; the persisted marker blocks uncertain remount retries.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  },[photo,locked,uploadUncertain,currentFiles,draft.id])
  useEffect(()=>{
    if(!ready||locked||holdUpload||uploadUncertain||requestedStage!=='upload'||config||configuring.current)return
    configuring.current=true
    startTransition(async()=>{
      const r=await readManualConfigurationAction(draft.id)
      if(r.ok){setConfig(r.value);setFeedback(previous=>({...previous,text:''}))}
      else setFeedback(previous=>({...previous,text:r.message}))
      configuring.current=false
    })
  },[ready,locked,holdUpload,uploadUncertain,requestedStage,draft.id,config])
  useEffect(()=>{
    if(locked||stage!=='upload')return
    let disposed=false
    const refresh=()=>{if(document.visibilityState!=='visible'||inFlight.current)return;startTransition(async()=>{
      const r=await readManualFilesAction(draft.id)
      if(!disposed&&r.ok)setFileRead({source:files,value:r.value})
    })}
    window.addEventListener('focus',refresh);window.addEventListener('pageshow',refresh);document.addEventListener('visibilitychange',refresh)
    return()=>{disposed=true;window.removeEventListener('focus',refresh);window.removeEventListener('pageshow',refresh);document.removeEventListener('visibilitychange',refresh)}
  },[draft.id,locked,stage,files])
  function retryAnalysis(){if(analysisInFlight.current)return;void run(async()=>{
    const r=await requestManualAnalysisAction(draft.id);if(!r.ok)throw new Error(r.message)
    try{if(!r.value.files.some(file=>file.analysisStatus===null))window.sessionStorage.removeItem('swiftpress:manual-analysis-pending:'+draft.id)}catch{}
    setHoldUpload(false)
    setAnalysisRequestCycle(cycle=>cycle+1)
    setFiles(r.value.files);setMessage(r.value.notice??'',manualFileStateKey(r.value.files))
  })}
  async function saved(value:ManualCost){
    if(!ready||uploadUncertain||value.locked||!Number.isFinite(value.total)||value.total<=0)throw new Error('The authoritative cost is unavailable. Review this draft before continuing.')
    const r=await lockManualQuoteAction(draft.id);if(!r.ok)throw new Error(r.message)
    if(!r.value.locked||!Number.isFinite(r.value.total)||r.value.total<=0)throw new Error('The locked quote could not be verified. Refresh this draft before continuing.')
    setCost(r.value)
    setStage('payment')
    const p=await readManualPaymentAction(draft.id);if(!p.ok)throw new Error(p.message)
    if(p.value.state!=='awaiting_payment'||Number(p.value.amount)!==r.value.total)throw new Error('The locked quote and payment review disagree. Refresh this draft before continuing.')
    setReview(p.value);setMessage('')
    const lockedReview=await readManualLockedConfigurationAction(draft.id)
    setLockedConfigurationRead({source:initialLockedConfiguration,value:lockedReview.ok?lockedReview.value:null})
  }
  function readPayment(){void run(async()=>{const p=await readManualPaymentAction(draft.id);if(!p.ok)throw new Error(p.message);setReview(p.value);const lockedReview=await readManualLockedConfigurationAction(draft.id);setLockedConfigurationRead({source:initialLockedConfiguration,value:lockedReview.ok?lockedReview.value:null})})}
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
      {stage==='upload'&&!locked&&<div className="space-y-6"><ManualFileIntake key={draft.id} id={draft.id} photo={photo} files={currentFiles} onFilesChanged={value=>{if(manualFileStateKey(value)!==manualFileStateKey(currentFiles)){setConfig(null);setCostRead({source:initialCost,value:null,fileKey:manualFileStateKey(value)})}setFiles(value);setHoldUpload(false)}} onUploadUncertainChange={setUploadUncertain} pending={busy} />{message.startsWith('Analysis needs recovery')&&<button type="button" disabled={busy||uploadUncertain} onClick={retryAnalysis} className={button}>Retry Analysis</button>}{!photo&&currentFiles.some(file=>file.analysisStatus!==null)&&<section aria-labelledby="manual-analysis-heading" className="space-y-3"><h3 id="manual-analysis-heading" className="text-lg font-bold text-[#19285f]">Document analysis</h3><ul aria-live="polite" className="divide-y rounded-xl border border-slate-200">{currentFiles.map(file=><li key={file.id} className="p-4 text-sm"><span className="font-semibold">{file.name}</span>: {analysisLabels[file.analysisStatus??'']??'Not started'}{file.totalPages!==null?` · ${file.totalPages} pages`:''}</li>)}</ul></section>}{ready&&config&&<ManualConfigurationForm {...config} onSaved={saved} onBack={()=>back('upload')} onPendingChange={setBusy} onDirty={()=>setCostRead({source:initialCost,value:null,fileKey:stateKey})}/>} {ready&&!config&&<button type="button" disabled={busy||uploadUncertain} className={button} onClick={()=>{void run(async()=>{const r=await readManualConfigurationAction(draft.id);if(!r.ok)throw new Error(r.message);setConfig(r.value)})}}>Retry loading configuration</button>}</div>}
      {stage==='payment'&&review?.state==='awaiting_payment'&&cost&&<div className="space-y-5"><section aria-label="Uploaded file details"><h2 className="font-bold text-[#19285f]">Uploaded files</h2><ul>{currentFiles.map(file=><li key={file.id}>{file.name}{file.totalPages!==null?` · ${file.totalPages} pages`:''}</li>)}</ul></section><ManualLockedConfigurationReview review={lockedConfiguration}/><ManualPaymentConfirmation review={review} cost={cost}/></div>}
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
