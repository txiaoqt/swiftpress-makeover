'use client'
import Image from 'next/image'
import { useEffect,useRef,useState } from 'react'
import { uploadManagedFile } from '../../lib/files/managed-upload'
import type { ManualFileState } from '../../lib/staff/manual-contract'
import { issueManualFileAction,registerManualFileAction,recoverManualFilesAction,cancelManualUploadAction,issueManualLinkAction,readManualLinkAction,validateManualFileAction,readManualFilesAction } from '../../app/staff/orders/create-manual/operational-actions'
import { manualUploadLinkDisplay,type ManualUploadLink } from '../../lib/staff/manual-upload-link'
import { manualFileStateKey,manualFilesValidated } from '../../lib/staff/manual-workflow'

async function displayLink(value:ManualUploadLink,started:number) {
  const display=manualUploadLinkDisplay(value,window.location.origin,performance.now()-started)
  if(!display)return null
  const deadline=performance.now()+display.remainingMs
  const {toDataURL}=await import('qrcode')
  const qr=await toDataURL(display.url,{width:240,margin:2})
  return performance.now()<deadline?{url:display.url,qr,expires:display.expires,deadline}:null
}

const button='min-h-11 rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-[#202D70] hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF] disabled:opacity-50'
export function ManualFileIntake({id,photo,files,onFilesChanged,onUploadUncertainChange,pending}:{id:string;photo:boolean;files:ManualFileState[];onFilesChanged:(files:ManualFileState[])=>void;onUploadUncertainChange?:(uncertain:boolean)=>void;pending:boolean}) {
  const [method,setMethod]=useState<'staff'|'customer'>('staff')
  const [canCancel,setCanCancel]=useState(false)
  const [selected,setSelected]=useState<File|null>(null),[working,setWorking]=useState(false),[uncertain,setUncertainState]=useState(false)
  const setUncertain=(value:boolean)=>{setUncertainState(value);onUploadUncertainChange?.(value)}
  const stateKey=manualFileStateKey(files)
  const [feedback,setFeedback]=useState({source:stateKey,text:''})
  const message=feedback.source===stateKey?feedback.text:''
  const setMessage=(text:string,source=stateKey)=>setFeedback({source,text})
  const [link,setLink]=useState<Awaited<ReturnType<typeof displayLink>>>(null),[linkReadPending,setLinkReadPending]=useState(true)
  const recoveryKey='swiftpress:manual-upload-pending:'+id
  const inFlight=useRef(false),attempt=useRef<string|null>(null),input=useRef<HTMLInputElement>(null)
  const busy=working||pending
  useEffect(()=>{
    let cancelled=false
    const started=performance.now()
    void readManualLinkAction(id).then(async result=>{
      if(!result.ok)throw new Error(result.message)
      const restored=result.value?await displayLink(result.value,started):null
      if(!cancelled){setLink(restored);setUncertain(!!window.sessionStorage.getItem('swiftpress:manual-upload-pending:'+id))}
    }).catch(()=>{if(!cancelled)setFeedback({source:stateKey,text:'Temporary customer access could not be read. Reload this page before creating a link.'})})
      .finally(()=>{if(!cancelled)setLinkReadPending(false)})
    return ()=>{cancelled=true}
    // File/analysis updates must not reissue or renew the original credential.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  },[id])
  useEffect(()=>{
    if(!link)return
    const timeout=window.setTimeout(()=>setLink(null),Math.max(0,link.deadline-performance.now()))
    return ()=>window.clearTimeout(timeout)
  },[link])
  async function run(task:()=>Promise<void>){if(inFlight.current||pending)return;inFlight.current=true;setWorking(true);setMessage('');try{await task()}catch(e){setMessage(e instanceof Error?e.message:'This upload operation is unavailable.')}finally{attempt.current=null;setCanCancel(false);inFlight.current=false;setWorking(false)}}
  async function refresh(){const r=await readManualFilesAction(id);if(!r.ok)throw new Error(r.message);onFilesChanged(r.value);return r.value}
  function upload(file:File){void run(async()=>{
    if(!file.name||file.name!==file.name.trim()||/[\/\\\u0000-\u001f]/.test(file.name)||!/^[a-z0-9.+-]+\/[a-z0-9.+-]+$/.test(file.type)||!Number.isSafeInteger(file.size)||file.size<1)throw new Error('Invalid file declaration.')
    if(window.sessionStorage.getItem(recoveryKey)){setUncertain(true);throw new Error('An earlier upload needs recovery before another file can be sent.')}
    window.sessionStorage.setItem(recoveryKey,'pending');setUncertain(true)
    const issued=await issueManualFileAction(id,file.name,file.type,file.size)
    if(!issued.ok)throw new Error(issued.message)
    attempt.current=issued.value.attempt_id;setCanCancel(true);window.sessionStorage.setItem(recoveryKey,issued.value.attempt_id)
    await uploadManagedFile(issued.value,file)
    const registered=await registerManualFileAction(id,issued.value.attempt_id)
    if(!registered.ok)throw new Error(registered.message)
    window.sessionStorage.removeItem(recoveryKey);setUncertain(false);setSelected(null);attempt.current=null;setCanCancel(false)
    if(input.current)input.current.value=''
    const updated=await refresh()
    setMessage('File received. Validation starts automatically; its result appears below.',manualFileStateKey(updated))
  })}
  function recover(){void run(async()=>{
    const r=await recoverManualFilesAction(id);if(!r.ok)throw new Error(r.message)
    const updated=await refresh()
    if(r.value.file_id){window.sessionStorage.removeItem(recoveryKey);setUncertain(false);attempt.current=null;setMessage('The uploaded file was recovered. Check its validation status below.',manualFileStateKey(updated))}
    else{setUncertain(true);setMessage('The earlier upload is not yet confirmed. Ask for assistance before sending a replacement.')}
  })}
  function issueLink(){void run(async()=>{const started=performance.now();const r=await issueManualLinkAction(id);if(!r.ok)throw new Error(r.message);setLink(await displayLink(r.value,started));setMessage('The customer can scan this QR or open the same temporary browser link.')})}
  return <section aria-labelledby="manual-files-heading" className="space-y-6">
    <div><h2 id="manual-files-heading" className="text-xl font-bold text-[#111C3C]">Receive files</h2><p className="mt-1 text-sm text-[#767F90]">Choose how to receive files. Validation begins after upload.</p></div>
    <fieldset disabled={busy} className="space-y-3"><legend className="text-sm font-semibold text-[#111C3C]">Upload method</legend><div className="grid gap-3 sm:grid-cols-2">
      {([['staff','Staff Direct Upload'],['customer','Customer QR / Browser Link']] as const).map(([value,label])=><label key={value} className={'flex min-h-16 cursor-pointer items-center gap-3 rounded-xl border px-4 py-3 text-sm font-semibold transition-colors focus-within:ring-2 focus-within:ring-[#4673FF] '+(method===value?'border-[#4673FF] bg-[#4673FF]/[0.06] text-[#202D70]':'border-slate-200 bg-white text-[#111C3C] hover:border-slate-300')}><input type="radio" name={'manual-upload-method-'+id} value={value} checked={method===value} onChange={()=>{setMethod(value);setMessage('')}} className="accent-[#4673FF]"/>{label}</label>)}
    </div></fieldset>
    {method==='staff'?<div className="space-y-3"><label className={'relative flex min-h-52 flex-col items-center justify-center rounded-2xl border-2 border-dashed px-4 py-6 text-center transition-colors focus-within:ring-2 focus-within:ring-[#4673FF] focus-within:ring-offset-2 '+(busy||uncertain?'cursor-not-allowed border-slate-200 bg-slate-50 opacity-70':'cursor-pointer border-[#202D70]/30 bg-[#4673FF]/[0.025] hover:border-[#4673FF] hover:bg-[#4673FF]/[0.05]')}><input ref={input} type="file" disabled={busy||uncertain} onChange={e=>{const file=e.target.files?.[0];if(!file)return;setSelected(file);upload(file)}} className="sr-only" aria-label="Choose a file to upload"/><span aria-hidden="true" className="flex size-11 items-center justify-center rounded-xl bg-[#4673FF]/[0.09] text-[#202D70]"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className="size-6"><path d="M12 16V4m0 0L8 8m4-4 4 4M4 16v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2"/></svg></span><span className="mt-3 text-base font-bold text-[#111C3C]">{working?'Uploading file...':'Choose a file to upload'}</span><span className="mt-1 text-sm text-[#767F90]">{working?'Please wait while the file is sent.':'Upload starts automatically after file selection.'}</span><span aria-hidden="true" className="mt-4 inline-flex min-h-11 items-center rounded-lg bg-[#4673FF] px-5 text-sm font-semibold text-white">{working?<><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" className="mr-2 size-4 animate-spin"><path d="M12 3a9 9 0 1 1-9 9"/></svg>Uploading...</>:'Choose File'}</span></label>{selected&&<p className="break-words text-sm text-[#103955]">Selected: <span className="font-semibold">{selected.name}</span></p>}<p className="text-xs text-[#767F90]">File type and size are checked before admission. Uploaded files must pass validation before this order can continue.</p></div>:<div className="space-y-3 rounded-xl border border-[#4673FF]/30 bg-[#4673FF]/[0.06] p-4 sm:p-5">
      {link?<><Image src={link.qr} alt="Temporary customer upload QR code" width={240} height={240} unoptimized/><p className="break-all text-sm"><a href={link.url} target="_blank" rel="noreferrer noopener" className="text-blue-700 underline">Open customer upload link</a></p><button type="button" disabled={busy} className={button} onClick={()=>void run(async()=>{await navigator.clipboard.writeText(link.url);setMessage('Customer upload link copied.')})}>Copy browser link</button><p className="text-sm text-slate-700">Expires {new Date(link.expires).toLocaleTimeString()}. Expiration does not abandon this order.</p></>:<><p className="text-sm text-slate-700">The customer can upload from their own device using a temporary order-specific link.</p><button type="button" onClick={issueLink} disabled={busy||linkReadPending} className={button}>{linkReadPending?'Loading upload access…':'Show customer QR / link'}</button></>}
    </div>}
    <section aria-labelledby="manual-uploaded-files"><h3 id="manual-uploaded-files" className="font-bold text-[#111C3C]">Current files</h3>{files.length===0?<p className="mt-3 rounded-xl border border-dashed border-slate-200 p-5 text-sm text-[#767F90]">No files uploaded yet.</p>:<ul aria-live="polite" className="mt-3 divide-y divide-slate-100 overflow-hidden rounded-xl border border-slate-200 bg-slate-50">{files.map(file=><li key={file.id} className="flex flex-wrap items-start justify-between gap-2 p-4"><p className="min-w-0 break-words font-semibold text-[#111C3C]">{file.name}</p><p className={'rounded-full px-2.5 py-1 text-xs font-semibold '+(file.validationStatus==='valid'?'bg-emerald-50 text-emerald-800':file.validationStatus==='invalid'?'bg-red-50 text-red-800':'bg-amber-50 text-amber-900')}>{file.validationStatus==='valid'?'Validation passed':file.validationStatus==='invalid'?'Validation failed':'Validation pending'}</p>{file.message&&<p className="w-full text-sm text-red-800">{file.message}</p>}</li>)}</ul>}</section>
    {uncertain&&<div role="alert" className="rounded-xl border border-amber-200 bg-amber-50 px-4 py-3 text-sm text-amber-950"><p className="font-semibold">Upload status needs review</p><p className="mt-1">{message||'An earlier upload needs recovery. Do not send the same file again until its status is confirmed.'}</p><p className="mt-1">Open Upload Help &amp; Recovery below to check the attempt. Do not retry the file until its status is confirmed.</p></div>}
    {!uncertain&&message&&<p role="status" aria-live="polite" className="rounded-lg border border-slate-200 bg-slate-50 px-4 py-3 text-sm text-[#103955]">{message}</p>}
    <details className="group rounded-xl border border-slate-200 bg-white"><summary className="flex cursor-pointer list-none items-center gap-2 rounded-xl px-4 py-3 text-sm font-semibold text-[#202D70] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF]"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" className="size-4"><circle cx="12" cy="12" r="9"/><path d="M12 11v5m0-8h.01"/></svg>Upload Help &amp; Recovery<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" className="ml-auto size-4 transition-transform group-open:rotate-180"><path d="m6 9 6 6 6-6"/></svg></summary><div className="border-t border-slate-100 px-4 pb-4"><p className="mt-3 text-sm text-[#767F90]">Use recovery if an upload or validation did not finish. If recovery cannot confirm an upload, seek assistance before sending another file.</p><div className="mt-3 flex flex-wrap gap-3"><button type="button" onClick={recover} disabled={busy} className={button}>Recover upload</button>{files.filter(file=>file.validationStatus==='pending').map(file=><button key={file.id} type="button" disabled={busy} className={button} onClick={()=>void run(async()=>{const r=await validateManualFileAction(id,file.id);if(!r.ok)throw new Error(r.message);onFilesChanged(r.value)})}>Retry validation: {file.name}</button>)}{working&&canCancel&&<button type="button" className={button} onClick={()=>{const attemptId=attempt.current;if(!canCancel||!inFlight.current||!attemptId)return;void cancelManualUploadAction(id,attemptId).then(r=>setMessage(r.ok?'This upload will not be registered. A transfer already started may still finish; recover its status before sending another file.':r.message))}}>Stop accepting this upload</button>}</div></div></details>
    {!manualFilesValidated(files)&&files.length>0&&<p className="text-sm text-slate-600">Every uploaded file must pass validation before you can proceed.</p>}
    {photo&&<p className="text-sm text-slate-600">Photo Print continues to Configuration after image validation. It does not use document analysis.</p>}
    {!photo&&manualFilesValidated(files)&&files.some(file=>file.analysisStatus===null)&&<p className="text-sm text-slate-600">Document analysis starts after validation. Wait for the trusted results before configuring this order.</p>}
  </section>
}
