'use client'
import { ManualPhotoPreferences } from './manual-photo-preferences'
import { DocumentQuoteCompletion } from '../order/document-quote-completion'
import { useAnalysisDispatchRecovery } from '../../lib/order/use-analysis-dispatch-recovery'
import Link from 'next/link'
import { startTransition,useEffect,useLayoutEffect,useId,useRef,useState } from 'react'
import { useRouter } from 'next/navigation'
import { ManualFileIntake } from './manual-file-intake'
import { ManualConfigurationForm } from './manual-configuration-form'
import { ManualLockedConfigurationReview } from './manual-locked-configuration-review'
import type { FinishingAvailability } from '../../lib/order/finishing-semantics'
import { PendingDocumentPreferences } from '../order/pending-document-preferences'
import type { PendingDocumentPreferences as PendingPreferencesContract } from '../../lib/order/pending-document-preferences'
import { useDocumentPreferences } from '../../lib/order/use-document-preferences'
import { type UnifiedPreferences, unifiedFileSetKey } from '../../lib/order/unified-order-state'
import { UnifiedOrderSection } from '../order/unified-order-section'
import { OrderProcessingStatus } from '../order/order-processing-status'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
import { ManualPaymentConfirmation } from './manual-payment-confirmation'
import type { ManualDraft } from '../../lib/staff/manual-drafts'
import { manualUuid,type ManualFileState,type ManualConfiguration,type ManualDocumentPage,type ManualCost,type ManualPaymentReview,type ManualLockedReview } from '../../lib/staff/manual-contract'
import { manualAnalysisComplete,manualFilesValidated,manualFileStateKey,type ManualWorkflowStage } from '../../lib/staff/manual-workflow'
import { readManualFilesAction,readManualConfigurationAction,calculateManualCostAction,requestManualAnalysisAction,recoverManualAnalysisAction,lockManualQuoteAction,readManualPaymentAction,readManualLockedConfigurationAction,closeManualDraftAction } from '../../app/staff/orders/create-manual/operational-actions'

const button='min-h-11 rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50'


export function ManualOperationalWorkspace({draft,files,initialCost,initialReview,initialLockedConfiguration=null,finishingAvailability=null,pendingPreferences=null}:{pendingPreferences?:PendingPreferencesContract|null;finishingAvailability?:FinishingAvailability[]|null;draft:ManualDraft;files:ManualFileState[];initialCost:ManualCost|null;initialReview:ManualPaymentReview|null;initialLockedConfiguration?:ManualLockedReview|null}) {
  const router=useRouter(),inFlight=useRef(false)
  const leaveDialog=useRef<HTMLDialogElement>(null),leaveClosingAfterSuccess=useRef(false),leaveTitle=useId(),leaveDescription=useId()
  const photo=draft.serviceCode==='photo_print'
  const retained=useDocumentPreferences(photo||draft.configurationLockedAt?null:{role:'manual',submissionId:draft.id,service:draft.serviceCode})
  const preferences=retained.preferences
  const [fileRead,setFileRead]=useState({source:files,value:files})
  const currentFiles=fileRead.source===files?fileRead.value:files
  const setFiles=(value:ManualFileState[])=>setFileRead({source:files,value})
  const [costRead,setCostRead]=useState({source:initialCost,value:initialCost,fileKey:manualFileStateKey(files)})
  const candidateCost=costRead.source===initialCost&&costRead.fileKey===manualFileStateKey(currentFiles)?costRead.value:draft.configurationLockedAt?initialCost:null
  const cost=candidateCost?.locked||draft.configurationLockedAt||(retained.ready&&Object.keys(preferences).length===0)?candidateCost:null
  const setCost=(value:ManualCost)=>setCostRead({source:initialCost,value,fileKey:manualFileStateKey(currentFiles)})
  const [reviewRead,setReviewRead]=useState({source:initialReview,value:initialReview})
  const review=reviewRead.source===initialReview?reviewRead.value:initialReview
  const setReview=(value:ManualPaymentReview)=>setReviewRead({source:initialReview,value})
  const [lockedConfigurationRead,setLockedConfigurationRead]=useState({source:initialLockedConfiguration,value:initialLockedConfiguration})
  const lockedConfiguration=lockedConfigurationRead.source===initialLockedConfiguration?lockedConfigurationRead.value:initialLockedConfiguration
  const [requestedStage,setStage]=useState<ManualWorkflowStage>(draft.configurationLockedAt?'payment':'upload')
  const [config,setConfig]=useState<{configuration:ManualConfiguration;pages:ManualDocumentPage[]}|null>(null),[busy,setBusy]=useState(false)
  const [configurationPending,setConfigurationPending]=useState(false),[configurationMessage,setConfigurationMessage]=useState('')
  const [leaving,setLeaving]=useState(false),[closed,setClosed]=useState(false),[leaveMessage,setLeaveMessage]=useState('')
  const [analysisRequestCycle,setAnalysisRequestCycle]=useState(0)
  const [holdUpload,setHoldUpload]=useState(false)
  const [uploadUncertain,setUploadUncertain]=useState(false)
  const [customerLink,setCustomerLink]=useState<{draftId:string;deadline:number}|null>(null)
  const customerLinkDeadline=customerLink?.draftId===draft.id?customerLink.deadline:null
  const analysisAttempt=useRef(''),analysisInFlight=useRef(false)
  const recoveryExhausted=useAnalysisDispatchRecovery(draft.id,
    !leaving && !closed && !photo && !draft.configurationLockedAt && !cost?.locked && !uploadUncertain && manualFilesValidated(currentFiles) &&
      !currentFiles.some(file=>file.analysisStatus==='failed') &&
      currentFiles.some(file=>file.analysisStatus===null||file.analysisStatus==='queued'||file.analysisStatus==='processing'),
    analysisRequestCycle, recoverManualAnalysisAction, () => router.refresh(), unifiedFileSetKey(currentFiles), !photo&&!leaving&&!closed)
  const stateKey=manualFileStateKey(currentFiles)
  const [feedback,setFeedback]=useState({source:stateKey,text:''})
  const message=feedback.source===stateKey?feedback.text:''
  const setMessage=(text:string,source=stateKey)=>setFeedback({source,text})
  const locked=!!draft.configurationLockedAt||!!cost?.locked
  const ready=manualFilesValidated(currentFiles)
  const analyzed=photo||manualAnalysisComplete(currentFiles)
  const [configurationDirty,setConfigurationDirty]=useState(false)
  const [saveCycle,setSaveCycle]=useState(0)
  const fileSet=unifiedFileSetKey(currentFiles)
  const [savedFileSet,setSavedFileSet]=useState('')
  const preferenceGeneration=useRef(0),currentFileSet=useRef(fileSet)
  useLayoutEffect(()=>{currentFileSet.current=fileSet},[fileSet])
  function stagePreferences(next:UnifiedPreferences){preferenceGeneration.current++;setConfigurationDirty(true);setCostRead({source:initialCost,value:null,fileKey:stateKey});retained.stage(next)}
  const stage:ManualWorkflowStage=locked?'payment':requestedStage
  async function run(work:()=>Promise<void>){if(inFlight.current||busy)return;inFlight.current=true;setBusy(true);setMessage('');try{await work()}catch(e){setMessage(e instanceof Error?e.message:'This order operation is unavailable.')}finally{inFlight.current=false;setBusy(false)}}
  function back(next:ManualWorkflowStage){if(busy||locked)return;setMessage('');if(next==='upload')setHoldUpload(true);setStage(next)}
  const configuring=useRef(false),configurationLoadedFor=useRef('')
  useEffect(()=>{
    if(leaving||closed||photo||locked||uploadUncertain||!manualFilesValidated(currentFiles)||currentFiles.some(file=>file.analysisStatus==='failed'))return
    const pending=currentFiles.filter(file=>file.analysisStatus===null).map(file=>file.id).sort().join(':')
    if(!pending||analysisAttempt.current===pending||analysisInFlight.current)return
    const key=`swiftpress:manual-analysis-pending:${draft.initiatingBranchAdminId}:${draft.id}:${pending}`
    let disposed=false,retainedAttempt=false
    try {
      retainedAttempt=window.sessionStorage.getItem(key)===pending
      window.sessionStorage.setItem(key,pending)
    } catch {queueMicrotask(()=>{if(!disposed)setMessage('Analysis needs recovery. Browser recovery storage is unavailable.')});return()=>{disposed=true}}
    analysisAttempt.current=pending;analysisInFlight.current=true
    startTransition(async()=>{
      try {
        if(retainedAttempt){
          const saved=await readManualFilesAction(draft.id)
          if(disposed)return
          if(!saved.ok)throw new Error(saved.message)
          // A marker is not a failed job; settle from the protected live result.
          // A changed file set gets its own subsequent, freshly authorized gate.
          if(!saved.value.some(file=>file.analysisStatus===null)||unifiedFileSetKey(saved.value)!==unifiedFileSetKey(currentFiles)){
            setFiles(saved.value);setAnalysisRequestCycle(cycle=>cycle+1)
            if(!saved.value.some(file=>file.analysisStatus===null))try{window.sessionStorage.removeItem(key)}catch{}
            return
          }
        }
        if(disposed)return
        const result=await requestManualAnalysisAction(draft.id)
        if(disposed)return
        if(!result.ok)throw new Error(result.message)
        setFiles(result.value.files);setAnalysisRequestCycle(cycle=>cycle+1)
        if(!result.value.files.some(file=>file.analysisStatus===null))try{window.sessionStorage.removeItem(key)}catch{}
        setMessage(result.value.notice??'',manualFileStateKey(result.value.files))
      } catch(error){if(!disposed)setMessage(error instanceof Error?`Analysis needs recovery: ${error.message}`:'Analysis needs recovery.')}
      finally{if(!disposed)analysisInFlight.current=false}
    })
    return()=>{disposed=true;analysisInFlight.current=false}
    // The protected request is idempotent; an uncertain remount first reads saved state.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  },[leaving,closed,photo,locked,uploadUncertain,currentFiles,draft.id,draft.initiatingBranchAdminId])

  useEffect(()=>{
    if(leaving||closed||(!ready&&!photo)||locked||holdUpload||uploadUncertain||requestedStage!=='upload'||(config&&(!photo||configurationLoadedFor.current===stateKey))||configuring.current)return
    configuring.current=true
    let disposed=false
    queueMicrotask(()=>{if(!disposed)setConfigurationPending(true)})
    startTransition(async()=>{
      try {
        const r=await readManualConfigurationAction(draft.id)
        if(!disposed){
          if(r.ok){configurationLoadedFor.current=stateKey;setConfig(r.value);setConfigurationMessage('')}
          else setConfigurationMessage(r.message)
        }
      }catch{if(!disposed)setConfigurationMessage('Preferences could not be loaded. Retry without uploading again.')}
      finally{if(!disposed){configuring.current=false;setConfigurationPending(false)}}
    })
    return()=>{disposed=true;configuring.current=false}
  },[leaving,closed,photo,ready,locked,holdUpload,uploadUncertain,requestedStage,draft.id,config,stateKey])
  useEffect(()=>{
    if(leaving||closed||locked||stage!=='upload')return
    let disposed=false,reading=false
    let timer:ReturnType<typeof setTimeout>|undefined
    let attempts=0
    const active=currentFiles.some(file=>file.validationStatus==='pending'||file.analysisStatus==='queued'||file.analysisStatus==='processing')
    const schedule=()=>{
      if(disposed||attempts>=65)return
      const remaining=customerLinkDeadline===null?0:customerLinkDeadline-performance.now()
      // Only active file work or a known live customer upload link warrants
      // reads. The link-only observer stops at expiry, with one final read.
      const delay=active?8000:remaining>0?Math.min(15000,remaining):null
      if(delay!==null){clearTimeout(timer);timer=setTimeout(()=>void refresh(),delay)}
    }
    async function refresh(){
      if(disposed||reading)return
      if(document.visibilityState!=='visible'||inFlight.current||analysisInFlight.current||configuring.current||busy||uploadUncertain){schedule();return}
      reading=true;attempts++
      try{
        const r=await readManualFilesAction(draft.id)
        if(!disposed&&r.ok&&manualFileStateKey(r.value)!==stateKey){
          if(!photo&&unifiedFileSetKey(r.value)!==unifiedFileSetKey(currentFiles))setConfig(null);setCostRead({source:initialCost,value:null,fileKey:manualFileStateKey(r.value)})
          setFileRead({source:files,value:r.value})
        }
      }catch{/* Read failures must not initiate another write. */}
      finally{reading=false;schedule()}
    }
    const onFocus=()=>{void refresh()}
    schedule()
    window.addEventListener('focus',onFocus);window.addEventListener('pageshow',onFocus);document.addEventListener('visibilitychange',onFocus)
    return()=>{disposed=true;clearTimeout(timer);window.removeEventListener('focus',onFocus);window.removeEventListener('pageshow',onFocus);document.removeEventListener('visibilitychange',onFocus)}
    // eslint-disable-next-line react-hooks/exhaustive-deps
  },[leaving,closed,draft.id,locked,stage,files,stateKey,initialCost,busy,uploadUncertain,customerLinkDeadline])
  function retryAnalysis(){if(analysisInFlight.current)return;void run(async()=>{
    const r=await requestManualAnalysisAction(draft.id);if(!r.ok)throw new Error(r.message)
    try{if(!r.value.files.some(file=>file.analysisStatus===null))window.sessionStorage.removeItem('swiftpress:manual-analysis-pending:'+draft.id)}catch{}
    setHoldUpload(false)
    setAnalysisRequestCycle(cycle=>cycle+1)
    setFiles(r.value.files);setMessage(r.value.notice??'',manualFileStateKey(r.value.files))
  })}
  async function saved(value:ManualCost|null){
    if(value===null){const refreshed=await readManualConfigurationAction(draft.id);if(!refreshed.ok)throw new Error(refreshed.message);setConfig(refreshed.value);retained.clear();setConfigurationDirty(false);setSavedFileSet(fileSet);setSaveCycle(c=>c+1);setMessage('');return}
    if(!ready||!analyzed||uploadUncertain||value.locked||!Number.isFinite(value.total)||value.total<=0)throw new Error('The authoritative cost is unavailable. Review this draft before continuing.')
    // Keep the quote editable until the staff explicitly proceeds to payment.
    retained.clear()
    setCost(value)
    setConfigurationDirty(false);setSavedFileSet(fileSet)
    setMessage('')
  }
  function proceedToPayment(){void run(async()=>{
    if(!ready||!analyzed||uploadUncertain||!cost||cost.locked||!Number.isFinite(cost.total)||cost.total<=0)throw new Error('Save and review the current configuration before proceeding.')
    const r=await lockManualQuoteAction(draft.id);if(!r.ok)throw new Error(r.message)
    if(!r.value.locked||!Number.isFinite(r.value.total)||r.value.total<=0)throw new Error('The locked quote could not be verified. Refresh this draft before continuing.')
    const p=await readManualPaymentAction(draft.id);if(!p.ok)throw new Error(p.message)
    if(p.value.state!=='awaiting_payment'||Number(p.value.amount)!==r.value.total)throw new Error('The locked quote and payment review disagree. Refresh this draft before continuing.')
    setCost(r.value)
    setReview(p.value)
    setStage('payment')
    const lockedReview=await readManualLockedConfigurationAction(draft.id)
    setLockedConfigurationRead({source:initialLockedConfiguration,value:lockedReview.ok?lockedReview.value:null})
    setMessage('')
  })}
  function readPayment(){void run(async()=>{const p=await readManualPaymentAction(draft.id);if(!p.ok)throw new Error(p.message);setReview(p.value);const lockedReview=await readManualLockedConfigurationAction(draft.id);setLockedConfigurationRead({source:initialLockedConfiguration,value:lockedReview.ok?lockedReview.value:null})})}
  async function close(){
    if(inFlight.current||busy||closed)return
    inFlight.current=true;setLeaving(true);setBusy(true);setLeaveMessage('')
    try{
      const key='swiftpress:manual-terminal:'+draft.id
      const stored=window.localStorage.getItem(key)
      if(stored&&!manualUuid.test(stored))throw new Error('Draft recovery is unavailable in this browser.')
      const request=stored??crypto.randomUUID()
      window.localStorage.setItem(key,request)
      const r=await closeManualDraftAction(draft.id,request)
      if(!r.ok)throw new Error(r.message)
      // Keep the idempotency identity for a stale tab/back navigation.
      setClosed(true);retained.clear();leaveClosingAfterSuccess.current=true
      leaveDialog.current?.close();router.replace('/staff/orders/create-manual')
    }catch(error){setLeaveMessage(error instanceof Error?error.message:'Leaving this draft could not be confirmed. Retry to check its saved outcome.');setLeaving(false)}
    finally{inFlight.current=false;setBusy(false)}
  }
  const configurationFeedback=<>{configurationPending&&<OrderProcessingStatus label="Loading preferences" indicator="spinner"/>}{configurationMessage&&<p role="status" className="mt-2 text-sm text-slate-600">{configurationMessage}</p>}{!configurationPending&&configurationMessage&&<button type="button" disabled={busy||uploadUncertain||leaving} className={button} onClick={()=>{void run(async()=>{const r=await readManualConfigurationAction(draft.id);if(!r.ok){setConfigurationMessage(r.message);return}configurationLoadedFor.current=stateKey;setConfig(r.value);setConfigurationMessage('')})}}>Retry loading preferences</button>}</>
  if(closed)return <p role="status">Draft closed. Returning to Manual Orders...</p>
  return <section className="mt-5 space-y-5">
    {!leaving&&retained.ready&&Object.keys(preferences).length===0&&analyzed&&ready&&config&&!locked&&!cost&&!configurationDirty&&(savedFileSet===fileSet||!!('paper_size' in config.configuration&&config.configuration.paper_size)||!!('selected_option_code' in config.configuration&&config.configuration.selected_option_code))?<DocumentQuoteCompletion scope={JSON.stringify([draft.id,fileSet,config.configuration,saveCycle])} complete={async()=>{const generation=preferenceGeneration.current;const r=await calculateManualCostAction(draft.id);if(!r.ok||preferenceGeneration.current!==generation||currentFileSet.current!==fileSet)return false;await saved(r.value);return true}}/>:null}
    <div className="min-w-0">
      {stage==='upload'&&!locked&&<div className="space-y-[18px]"><UnifiedOrderSection step={1} title="File Intake" description="Keep the existing staff upload and Customer QR / Browser Link options."><ManualFileIntake key={draft.id} id={draft.id} photo={photo} files={currentFiles} onFilesChanged={value=>{if(manualFileStateKey(value)!==manualFileStateKey(currentFiles)){if(!photo)setConfig(null);setCostRead({source:initialCost,value:null,fileKey:manualFileStateKey(value)})}setFiles(value);setHoldUpload(false)}} onUploadUncertainChange={setUploadUncertain} onCustomerLinkDeadline={setCustomerLink} pending={busy} />{recoveryExhausted&&<p role="status" className="mt-2 text-xs text-orange-700">Analysis is taking longer than expected. Refresh to check its status before retrying.</p>}{message.startsWith('Analysis needs recovery')&&<button type="button" disabled={busy||uploadUncertain} onClick={retryAnalysis} className={button}>Retry Analysis</button>}</UnifiedOrderSection>{photo&&!config&&<UnifiedOrderSection step={2} title="Photo Print Options">{configurationFeedback}</UnifiedOrderSection>}{(!ready||!config)&&!photo&&<PendingDocumentPreferences feedback={configurationFeedback} actor="manual" id={draft.id} contract={pendingPreferences} finishingAvailability={finishingAvailability} onSaved={()=>{retained.clear();setConfigurationDirty(false);setConfig(null);router.refresh()}} service={draft.serviceCode} staged={preferences} disabled={!retained.ready} onStage={stagePreferences}/ >}{(ready||photo)&&config&&retained.ready&&<UnifiedOrderSection step={2} title={photo?"Photo Print Options":"Print Preferences"} description="Choose your printing options.">{config.configuration.service_code==='photo_print'?<ManualPhotoPreferences configuration={config.configuration} onSaved={saved} onPendingChange={setBusy} onDirty={()=>{preferenceGeneration.current++;setConfigurationDirty(true);setCostRead({source:initialCost,value:null,fileKey:stateKey})}}/>:<ManualConfigurationForm {...config} analysisComplete={analyzed} hasSavedConfiguration={!!initialCost||!!('paper_size' in config.configuration&&config.configuration.paper_size)} quoteCurrent={!!cost} initialPreferences={preferences} onStage={photo?undefined:stagePreferences} onSaved={saved} onBack={()=>back('upload')} onPendingChange={setBusy} onDirty={()=>{preferenceGeneration.current++;setConfigurationDirty(true);setCostRead({source:initialCost,value:null,fileKey:stateKey})}}/>}{configurationFeedback}</UnifiedOrderSection>} {ready&&config&&cost&&!cost.locked&&<section className="space-y-4" aria-label="Itemized cost and payment next step"><UnifiedOrderSection step={3} title="Cost Summary" description="Existing authoritative Manual quotation." status={<span className="rounded-full bg-emerald-100 px-3 py-1.5 text-xs font-bold text-emerald-800">Current quote</span>}><div className="overflow-x-auto"><table className="w-full text-left text-xs sm:text-sm"><thead className="bg-[#c7d4ff] text-[11px] uppercase text-[#19285f]"><tr><th className="p-3">Description</th><th className="p-3 text-right">Quantity</th><th className="p-3 text-right">Amount</th></tr></thead><tbody className="divide-y divide-slate-200">{cost.items.map(item=><tr key={item.id}><td className="break-words p-3 font-semibold text-[#19285f]">{item.description}</td><td className="p-3 text-right">{item.quantity}</td><td className="p-3 text-right font-bold text-[#19285f]">{formatPhp(item.amount)}</td></tr>)}</tbody></table></div><div className="mt-5 flex justify-between border-t border-slate-200 pt-5 text-xl font-bold text-[#19285f]"><span>Total Amount</span><span>{formatPhp(cost.total)}</span></div></UnifiedOrderSection><div className="mx-auto mt-6 max-w-[540px]"><button type="button" disabled={busy||uploadUncertain} onClick={proceedToPayment} className="min-h-[52px] w-full rounded-lg bg-[#4774f6] px-6 py-3 font-bold text-white focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">Lock &amp; Proceed</button><p className="mt-2.5 text-center text-xs leading-5 text-slate-500">Locks this quotation and continues to Payment &amp; Confirmation (Cash / GCash at Counter).</p></div></section>} {(!cost||!ready||!config)&&<><UnifiedOrderSection step={3} title="Cost Summary" description="The authoritative amount appears after valid preferences have been saved."><div role="status" className="flex justify-between border-t border-slate-200 pt-5 text-xl font-bold text-[#19285f]"><span>Total Amount</span><span>—</span></div></UnifiedOrderSection><div className="mx-auto mt-6 max-w-[540px]"><button type="button" disabled className="min-h-[52px] w-full rounded-lg bg-[#4774f6] px-5 font-bold text-white opacity-40">Lock &amp; Proceed</button></div></>} </div>}
      {stage==='payment'&&review?.state==='awaiting_payment'&&cost&&<div className="space-y-5"><section aria-label="Uploaded file details"><h2 className="font-bold text-[#19285f]">Uploaded files</h2><ul>{currentFiles.map(file=><li key={file.id}>{file.name}{file.totalPages!==null?` · ${file.totalPages} pages`:''}</li>)}</ul></section><ManualLockedConfigurationReview review={lockedConfiguration}/><ManualPaymentConfirmation review={review} cost={cost}/></div>}
      {stage==='payment'&&review?.state==='confirmed'&&<p>This Manual Order is confirmed. <Link href={'/staff/orders/'+review.orderId} className="font-semibold text-blue-700 underline">Open the canonical order</Link>.</p>}
      {stage==='payment'&&!review&&<section className="space-y-4"><h2 className="text-2xl font-bold text-[#19285f]">Payment</h2><p className="text-sm text-slate-700">The quotation is locked. Load the payment review to continue; configuration can no longer be edited.</p><button type="button" disabled={busy} className={button} onClick={readPayment}>Load payment review</button></section>}
    </div>
    {message&&<OrderProcessingStatus label={message} indicator="none"/>}
    <div className="mx-auto w-full max-w-[540px]"><button type="button" disabled={busy||leaving} onClick={()=>{setLeaveMessage('');leaveDialog.current?.showModal()}} className="min-h-[52px] w-full rounded-lg px-6 py-3 font-semibold text-slate-700 hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">Leave Draft</button></div>
    <dialog ref={leaveDialog} aria-labelledby={leaveTitle} aria-describedby={leaveDescription} aria-busy={busy} onCancel={event=>{if(inFlight.current)event.preventDefault()}} onClose={()=>{if(inFlight.current&&!leaveClosingAfterSuccess.current)queueMicrotask(()=>leaveDialog.current?.showModal())}} className="m-auto w-[min(92vw,28rem)] rounded-2xl border border-slate-200 bg-white p-0 shadow-xl backdrop:bg-slate-950/40">
      <div className="p-6 sm:p-7"><h2 id={leaveTitle} className="text-xl font-bold text-[#111C3C]">Leave this draft?</h2><p id={leaveDescription} className="mt-3 text-sm leading-6 text-slate-700">This unpaid Manual Order will be permanently abandoned. You won&apos;t be able to reopen or resume it.</p>{leaveMessage&&<p role="alert" className="mt-4 text-sm font-semibold text-red-700">{leaveMessage}</p>}<div className="mt-6 flex flex-col-reverse gap-3 sm:flex-row sm:justify-end"><button type="button" disabled={busy} onClick={()=>leaveDialog.current?.close()} className={button}>Keep Draft</button><button type="button" disabled={busy} onClick={close} className="min-h-11 rounded-lg bg-red-700 px-4 py-2 font-semibold text-white focus-visible:ring-2 focus-visible:ring-red-700 disabled:opacity-60">Leave Draft</button></div></div>
    </dialog>
  </section>
}
