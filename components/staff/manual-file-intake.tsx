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

const button='min-h-11 rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50'
export function ManualFileIntake({id,photo,files,onFilesChanged,onUploadUncertainChange,pending}:{id:string;photo:boolean;files:ManualFileState[];onFilesChanged:(files:ManualFileState[])=>void;onUploadUncertainChange?:(uncertain:boolean)=>void;pending:boolean}) {
  const [method,setMethod]=useState<'staff'|'customer'>('staff')
  const [canCancel,setCanCancel]=useState(false)
  const [selected,setSelected]=useState<File|null>(null),[working,setWorking]=useState(false),[uncertain,setUncertainState]=useState(false)
  const setUncertain=(value:boolean)=>{setUncertainState(value);onUploadUncertainChange?.(value)}
  const stateKey=manualFileStateKey(files)
  const [feedback,setFeedback]=useState({source:stateKey,text:''})
  const message=feedback.source===stateKey?feedback.text:''
  const setMessage=(text:string)=>setFeedback({source:stateKey,text})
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
  function upload(){void run(async()=>{
    if(!selected)return
    if(window.sessionStorage.getItem(recoveryKey)){setUncertain(true);throw new Error('An earlier upload needs recovery before another file can be sent.')}
    window.sessionStorage.setItem(recoveryKey,'pending');setUncertain(true)
    const issued=await issueManualFileAction(id,selected.name,selected.type,selected.size)
    if(!issued.ok)throw new Error(issued.message)
    attempt.current=issued.value.attempt_id;setCanCancel(true);window.sessionStorage.setItem(recoveryKey,issued.value.attempt_id)
    await uploadManagedFile(issued.value,selected)
    const registered=await registerManualFileAction(id,issued.value.attempt_id)
    if(!registered.ok)throw new Error(registered.message)
    window.sessionStorage.removeItem(recoveryKey);setUncertain(false);setSelected(null);attempt.current=null;setCanCancel(false)
    if(input.current)input.current.value=''
    await refresh()
    setMessage('File received. Validation starts automatically; its result appears below.')
  })}
  function recover(){void run(async()=>{
    const r=await recoverManualFilesAction(id);if(!r.ok)throw new Error(r.message)
    await refresh()
    if(r.value.file_id){window.sessionStorage.removeItem(recoveryKey);setUncertain(false);attempt.current=null;setMessage('The uploaded file was recovered. Check its validation status below.')}
    else{setUncertain(true);setMessage('The earlier upload is not yet confirmed. Ask for assistance before sending a replacement.')}
  })}
  function issueLink(){void run(async()=>{const started=performance.now();const r=await issueManualLinkAction(id);if(!r.ok)throw new Error(r.message);setLink(await displayLink(r.value,started));setMessage('The customer can scan this QR or open the same temporary browser link.')})}
  return <section aria-labelledby="manual-files-heading" className="space-y-6">
    <h2 id="manual-files-heading" className="text-2xl font-bold text-[#19285f]">File Intake</h2>
    <p className="text-sm text-slate-600">Choose either method to add files to this order. Files are checked automatically after upload.</p>
    <fieldset disabled={busy} className="space-y-3"><legend className="text-sm font-semibold text-slate-700">Upload method</legend><div className="flex flex-wrap gap-3">
      {([['staff','Staff Direct Upload'],['customer','Customer QR / Browser Link']] as const).map(([value,label])=><label key={value} className={'flex min-h-12 cursor-pointer items-center gap-3 rounded-lg border px-4 py-3 text-sm font-semibold '+(method===value?'border-blue-600 bg-blue-50 text-[#19285f]':'border-slate-300 text-slate-700')}><input type="radio" name={'manual-upload-method-'+id} value={value} checked={method===value} onChange={()=>{setMethod(value);setMessage('')}}/>{label}</label>)}
    </div></fieldset>
    {method==='staff'?<div className="space-y-3 rounded-xl border border-slate-200 p-4"><label className="block text-sm font-semibold text-slate-700">Choose a file<input ref={input} type="file" disabled={busy||uncertain} onChange={e=>setSelected(e.target.files?.[0]??null)} className="mt-2 block w-full rounded-lg border border-slate-300 p-3 focus-visible:ring-2 focus-visible:ring-blue-700"/></label><button type="button" onClick={upload} disabled={busy||!selected||uncertain} className={button}>{working?'Uploading and validating…':'Upload selected file'}</button></div>:<div className="space-y-3 rounded-xl border border-blue-200 bg-blue-50 p-4">
      {link?<><Image src={link.qr} alt="Temporary customer upload QR code" width={240} height={240} unoptimized/><p className="break-all text-sm"><a href={link.url} target="_blank" rel="noreferrer noopener" className="text-blue-700 underline">Open customer upload link</a></p><button type="button" disabled={busy} className={button} onClick={()=>void run(async()=>{await navigator.clipboard.writeText(link.url);setMessage('Customer upload link copied.')})}>Copy browser link</button><p className="text-sm text-slate-700">Expires {new Date(link.expires).toLocaleTimeString()}. Expiration does not abandon this order.</p></>:<><p className="text-sm text-slate-700">The customer can upload from their own device using a temporary order-specific link.</p><button type="button" onClick={issueLink} disabled={busy||linkReadPending} className={button}>{linkReadPending?'Loading upload access…':'Show customer QR / link'}</button></>}
    </div>}
    <section aria-labelledby="manual-uploaded-files"><h3 id="manual-uploaded-files" className="font-bold text-[#19285f]">Uploaded files</h3>{files.length===0?<p className="mt-3 text-sm text-slate-600">No files uploaded yet.</p>:<ul aria-live="polite" className="mt-3 divide-y rounded-lg border border-slate-200">{files.map(file=><li key={file.id} className="p-4"><p className="break-words font-semibold">{file.name}</p><p className={'mt-1 text-sm '+(file.validationStatus==='valid'?'text-emerald-800':file.validationStatus==='invalid'?'text-red-800':'text-amber-900')}>{file.validationStatus==='valid'?'Validation passed':file.validationStatus==='invalid'?'Validation failed':'Validation pending'}</p>{file.message&&<p className="mt-1 text-sm text-red-800">{file.message}</p>}</li>)}</ul>}</section>
    <details className="rounded-lg border border-slate-200 p-4"><summary className="cursor-pointer text-sm font-semibold text-slate-700">Upload or validation help</summary><p className="mt-3 text-sm text-slate-600">Use recovery only if an upload or validation did not finish. Updates normally appear automatically.</p><div className="mt-3 flex flex-wrap gap-3"><button type="button" onClick={recover} disabled={busy} className={button}>Recover upload</button>{files.filter(file=>file.validationStatus==='pending').map(file=><button key={file.id} type="button" disabled={busy} className={button} onClick={()=>void run(async()=>{const r=await validateManualFileAction(id,file.id);if(!r.ok)throw new Error(r.message);onFilesChanged(r.value)})}>Retry validation: {file.name}</button>)}{working&&canCancel&&<button type="button" className={button} onClick={()=>{const attemptId=attempt.current;if(!canCancel||!inFlight.current||!attemptId)return;void cancelManualUploadAction(id,attemptId).then(r=>setMessage(r.ok?'This upload will not be registered. A transfer already started may still finish; recover its status before sending another file.':r.message))}}>Stop accepting this upload</button>}</div></details>
    {uncertain&&<p role="alert" className="text-sm text-amber-900">An earlier upload needs recovery. Do not send the same file again until its status is confirmed.</p>}
    <p role="status" aria-live="polite" className="text-sm text-slate-700">{message}</p>
    {!manualFilesValidated(files)&&files.length>0&&<p className="text-sm text-slate-600">Every uploaded file must pass validation before you can proceed.</p>}
    {photo&&<p className="text-sm text-slate-600">Photo Print continues to Configuration after image validation. It does not use document analysis.</p>}
    {!photo&&manualFilesValidated(files)&&files.some(file=>file.analysisStatus===null)&&<p className="text-sm text-slate-600">Document analysis starts after validation. Wait for the trusted results before configuring this order.</p>}
  </section>
}
