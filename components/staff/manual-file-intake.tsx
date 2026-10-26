'use client'
import Image from 'next/image'
import { useEffect,useRef,useState } from 'react'
import { uploadManagedFile } from '../../lib/files/managed-upload'
import type { ManualFileState } from '../../lib/staff/manual-contract'
import { issueManualFileAction,registerManualFileAction,recoverManualFilesAction,cancelManualUploadAction,issueManualLinkAction,readManualLinkAction,validateManualFileAction,readManualFilesAction,requestManualAnalysisAction } from '../../app/staff/orders/create-manual/operational-actions'
import { manualUploadLinkDisplay,type ManualUploadLink } from '../../lib/staff/manual-upload-link'

async function displayLink(value:ManualUploadLink,started:number) {
  const display=manualUploadLinkDisplay(value,window.location.origin,performance.now()-started)
  if(!display)return null
  const deadline=performance.now()+display.remainingMs
  const {toDataURL}=await import('qrcode')
  const qr=await toDataURL(display.url,{width:240,margin:2})
  return performance.now()<deadline?{url:display.url,qr,expires:display.expires,deadline}:null
}

const button='min-h-11 rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50'
export function ManualFileIntake({id,photo,initialFiles}:{id:string;photo:boolean;initialFiles:ManualFileState[]}) {
  // A protected server refresh supersedes earlier client reads. An asynchronous
  // response tied to old props cannot replace a newer MR-05 refresh result.
  const [fileRead,setFileRead]=useState({source:initialFiles,files:initialFiles})
  const files=fileRead.source===initialFiles?fileRead.files:initialFiles
  const setFiles=(next:ManualFileState[])=>setFileRead({source:initialFiles,files:next})
  const [selected,setSelected]=useState<File|null>(null),[busy,setBusy]=useState(false),[message,setMessage]=useState(''),[uncertain,setUncertain]=useState(false)
  const [link,setLink]=useState<Awaited<ReturnType<typeof displayLink>>>(null),[linkReadPending,setLinkReadPending]=useState(true)
  const recoveryKey=`swiftpress:manual-upload-pending:${id}`
  const inFlight=useRef(false),attempt=useRef<string|null>(null)
  useEffect(()=>{
    let cancelled=false
    const started=performance.now()
    void readManualLinkAction(id).then(async result=>{
      if(!result.ok)throw new Error(result.message)
      const restored=result.value?await displayLink(result.value,started):null
      if(!cancelled)setLink(restored)
    }).catch(()=>{if(!cancelled)setMessage('Temporary upload access could not be read. Refresh before issuing access.')})
      .finally(()=>{if(!cancelled)setLinkReadPending(false)})
    return ()=>{cancelled=true}
  },[id])
  useEffect(()=>{
    if(!link)return
    const timeout=window.setTimeout(()=>setLink(null),Math.max(0,link.deadline-performance.now()))
    return ()=>window.clearTimeout(timeout)
  },[link])
  async function run(task:()=>Promise<void>){if(inFlight.current)return;inFlight.current=true;setBusy(true);setMessage('');try{await task()}catch(e){setMessage(e instanceof Error?e.message:'Operation unavailable.')}finally{inFlight.current=false;setBusy(false)}}
  async function refresh(){const r=await readManualFilesAction(id);if(!r.ok)throw new Error(r.message);setFiles(r.value)}
  function upload(){void run(async()=>{
    if(!selected)return
    if(window.sessionStorage.getItem(recoveryKey)){setUncertain(true);throw new Error('Reconcile the retained upload before admitting another file.')}
    window.sessionStorage.setItem(recoveryKey,'pending');setUncertain(true)
    const issued=await issueManualFileAction(id,selected.name,selected.type,selected.size)
    if(!issued.ok)throw new Error(issued.message)
    attempt.current=issued.value.attempt_id;window.sessionStorage.setItem(recoveryKey,issued.value.attempt_id)
    await uploadManagedFile(issued.value,selected)
    const registered=await registerManualFileAction(id,issued.value.attempt_id)
    if(!registered.ok)throw new Error(registered.message)
    window.sessionStorage.removeItem(recoveryKey);setUncertain(false);setSelected(null);await refresh();setMessage('File registered. Use Check file to request trusted validation; analysis is a separate step.')
  })}
  function recover(){void run(async()=>{const r=await recoverManualFilesAction(id);if(!r.ok)throw new Error(r.message);await refresh();setMessage(r.value.file_id?'Accepted file registration recovered.':'No accepted file was recoverable. An earlier transfer may still be unresolved; reconcile with staff before admitting a replacement.');if(r.value.file_id){window.sessionStorage.removeItem(recoveryKey);setUncertain(false)}else setUncertain(true)})}
  function issueLink(){void run(async()=>{const started=performance.now();const r=await issueManualLinkAction(id);if(!r.ok)throw new Error(r.message);setLink(await displayLink(r.value,started));setMessage('QR and browser link share one temporary upload-only portal. Access expires automatically and closes with intake or abandonment.')})}
  return <section aria-labelledby="manual-files-heading" className="space-y-5">
    <h2 id="manual-files-heading" className="text-xl font-bold text-[#19285f]">File intake</h2>
    <p className="text-sm text-slate-600">Use an authorized staff device, or give the customer the temporary QR/browser link. Closing either browser does not abandon this draft.</p>
    <label className="block text-sm font-semibold">Staff Direct Upload<input type="file" disabled={busy||uncertain} onChange={e=>setSelected(e.target.files?.[0]??null)} className="mt-2 block w-full rounded-lg border p-3 focus-visible:ring-2 focus-visible:ring-blue-700"/></label>
    <div className="flex flex-wrap gap-3"><button type="button" onClick={upload} disabled={busy||!selected||uncertain} className={button}>Upload selected file</button><button type="button" onClick={recover} disabled={busy} className={button}>Reconcile uploads</button><button type="button" onClick={()=>void run(refresh)} disabled={busy} className={button}>Refresh files</button><button type="button" onClick={issueLink} disabled={busy||linkReadPending||!!link} className={button}>Issue QR / browser link</button>{busy&&<button type="button" onClick={()=>{if(attempt.current)void cancelManualUploadAction(id,attempt.current).then(r=>setMessage(r.ok?'Further registration is blocked. An in-flight physical write remains protected until resolved.':r.message))}} className={button}>Block current registration</button>}</div>
    {link&&<div className="rounded-lg border border-blue-200 bg-blue-50 p-4"><Image src={link.qr} alt="Temporary customer upload QR code" width={240} height={240} unoptimized/><p className="mt-3 break-all text-sm"><a href={link.url} target="_blank" rel="noreferrer noopener" className="text-blue-700 underline">Open the same upload portal</a></p><button type="button" disabled={busy} className={`${button} mt-3`} onClick={()=>void run(async()=>{await navigator.clipboard.writeText(link.url);setMessage('Temporary browser link copied.')})}>Copy browser link</button><p className="mt-2 text-sm">Expires {new Date(link.expires).toLocaleTimeString()}. This expiry does not close the draft.</p></div>}
    <ul className="divide-y rounded-lg border border-slate-200">{files.map(f=><li key={f.id} className="flex flex-wrap items-center justify-between gap-3 p-4"><div className="min-w-0"><p className="break-words font-semibold">{f.name}</p><p className="text-sm text-slate-600">Validation: {f.validationStatus}{!photo&&` · Analysis: ${f.analysisStatus??'not requested'}`}</p>{f.message&&<p className="text-sm text-red-800">{f.message}</p>}</div><button type="button" disabled={busy||f.validationStatus==='invalid'} className={button} onClick={()=>void run(async()=>{const r=await validateManualFileAction(id,f.id);if(!r.ok)throw new Error(r.message);setFiles(r.value)})}>Check file</button></li>)}</ul>
    {!photo&&<button type="button" disabled={busy||files.length===0||files.some(f=>f.validationStatus!=='valid')} className={button} onClick={()=>void run(async()=>{const r=await requestManualAnalysisAction(id);if(!r.ok)throw new Error(r.message);await refresh();setMessage('Document analysis requested through the existing analyzer queue. Refresh files to read its protected status.')})}>Request document analysis</button>}
    {photo&&<p className="text-sm text-slate-600">Photo Print uses image validation and its existing Photo configuration. It does not use document AFA.</p>}
    <p role="status" aria-live="polite" className="text-sm text-slate-700">{message}</p>
  </section>
}
