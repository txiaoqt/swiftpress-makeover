'use client'
import { useEffect,useRef,useState } from 'react'
import { parseManagedUpload,uploadManagedFile } from '../../lib/files/managed-upload'
import { manualRecord,manualUuid } from '../../lib/staff/manual-contract'

type Context={submissionId:string;branchId:string;extensions:string[];maximumBytes:number}
export function ManualUploadPortal({capabilityId}:{capabilityId:string}) {
  const [context,setContext]=useState<Context|null>(null),[file,setFile]=useState<File|null>(null),[message,setMessage]=useState('Checking upload access…'),[busy,setBusy]=useState(false),[closed,setClosed]=useState(false),[uncertain,setUncertain]=useState(false)
  const recoveryKey=`swiftpress:manual-portal-pending:${capabilityId}`
  const started=useRef(false),inFlight=useRef(false),attempt=useRef<string|null>(null)
  async function operation(body:Record<string,unknown>) {
    const response=await fetch(`/manual-intake/${capabilityId}/operations`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(body.operation==='register'?105_000:15_000),cache:'no-store',redirect:'error'})
    const value:unknown=await response.json()
    if(!response.ok||!manualRecord(value)||value.ok!==true)throw new Error('Upload outcome is unavailable. Reconcile before retrying or ask staff for renewed access.')
    return value.value
  }
  useEffect(()=>{
    if(started.current)return;started.current=true
    async function initialize(){
      let token=window.location.hash.slice(1)
      if(window.sessionStorage.getItem(recoveryKey))setUncertain(true)
      window.history.replaceState(null,'',window.location.pathname)
      if(window.location.protocol!=='https:'&&!['localhost','127.0.0.1','[::1]'].includes(window.location.hostname))throw new Error('Use the secure HTTPS upload portal supplied by staff.')
      if(token){
        if(!/^[0-9a-f]{64}$/.test(token))throw new Error('Invalid upload access.')
        const r=await fetch(`/manual-intake/${capabilityId}/exchange`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token}),signal:AbortSignal.timeout(15_000),cache:'no-store',redirect:'error'})
        token=''
        if(!r.ok)throw new Error('Upload access is expired, revoked or unavailable.')
      }
      const r=await operation({operation:'context'})
      if(!manualRecord(r)||typeof r.submissionId!=='string'||!manualUuid.test(r.submissionId)||typeof r.branchId!=='string'||!manualUuid.test(r.branchId)||!Array.isArray(r.extensions)||!r.extensions.every(x=>typeof x==='string')||!Number.isSafeInteger(r.maximumBytes))throw new Error('Invalid upload context.')
      setContext({submissionId:r.submissionId,branchId:r.branchId,extensions:r.extensions as string[],maximumBytes:r.maximumBytes as number});setMessage('Choose the file requested by staff.')
    }
    void initialize().catch(e=>setMessage(e instanceof Error?e.message:'Upload access unavailable.'))
    // This capability-scoped initialization performs no polling or writes of file bytes.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  },[capabilityId])
  async function recover(){if(inFlight.current)return;inFlight.current=true;setBusy(true);try{const r=await operation({operation:'recover'});if(!manualRecord(r)||typeof r.registered!=='boolean')throw new Error('Invalid recovery result.');if(r.registered){window.sessionStorage.removeItem(recoveryKey);setClosed(true);setUncertain(false)}else setUncertain(true);setMessage(r.registered?'Your file was recovered. Staff can see its automatic validation status.':'The upload is not yet confirmed. Ask staff before sending the file again.')}catch(e){setMessage(e instanceof Error?e.message:'Recovery unavailable.')}finally{inFlight.current=false;setBusy(false)}}
  async function upload(){
    if(!context||!file||inFlight.current||closed||uncertain)return
    if(file.size<1||file.size>context.maximumBytes){setMessage('This file does not meet the permitted size.');return}
    try{if(window.sessionStorage.getItem(recoveryKey)){setUncertain(true);setMessage('Reconcile the retained upload before retrying.');return}window.sessionStorage.setItem(recoveryKey,'pending')}catch{setMessage('Durable upload recovery is unavailable in this browser.');return}
    inFlight.current=true;setBusy(true);setUncertain(true)
    try{
      const value=await operation({operation:'issue',name:file.name,mime:file.type,size:file.size})
      const admission=parseManagedUpload(value,context.submissionId,context.branchId)
      if(!admission)throw new Error('Invalid shared upload admission.')
      attempt.current=admission.attempt_id
      await uploadManagedFile(admission,file)
      const r=await operation({operation:'register',attemptId:admission.attempt_id})
      if(!manualRecord(r)||r.registered!==true)throw new Error('Registration not confirmed.')
      window.sessionStorage.removeItem(recoveryKey);setClosed(true);setUncertain(false);setFile(null);setMessage(r.validation==='valid'?'Your file was received and passed validation.':r.validation==='invalid'?'Your file was received but did not pass validation. Ask staff to review it.':'Your file was received. Staff can see its automatic validation status.')
    }catch(e){setMessage(e instanceof Error?e.message:'Upload outcome uncertain. Reconcile before retrying.')}finally{inFlight.current=false;setBusy(false)}
  }
  async function cancel(){if(!attempt.current)return;try{const r=await operation({operation:'cancel',attemptId:attempt.current});if(!manualRecord(r)||r.adoptionClosed!==true)throw new Error('Cancellation unconfirmed.');setMessage('Further registration of this attempt is blocked. An in-flight transfer may still finish safely under the shared writer.')}catch{setMessage('Cancellation is unconfirmed. Ask staff to reconcile this attempt.')}}
  return <section className="mt-6 space-y-5 rounded-xl border border-slate-200 bg-white p-5">
    <label className="block text-sm font-semibold">Requested file<input type="file" disabled={!context||busy||closed||uncertain} accept={context?.extensions.map(x=>`.${x}`).join(',')} onChange={e=>setFile(e.target.files?.[0]??null)} className="mt-3 block w-full rounded-lg border p-3 focus-visible:ring-2 focus-visible:ring-blue-700"/></label>
    <div className="flex flex-wrap gap-3"><button type="button" disabled={!context||!file||busy||closed||uncertain} onClick={()=>void upload()} className="min-h-11 rounded-lg bg-blue-700 px-4 font-semibold text-white focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50">{busy?'Working…':'Send file to staff'}</button>{uncertain&&!busy&&<button type="button" onClick={()=>void recover()} className="min-h-11 rounded-lg border px-4 focus-visible:ring-2 focus-visible:ring-blue-700">Recover interrupted upload</button>}{busy&&<details><summary className="order-disclosure cursor-pointer text-sm">Upload help</summary><button type="button" onClick={()=>void cancel()} className="min-h-11 rounded-lg border px-4 focus-visible:ring-2 focus-visible:ring-blue-700">Stop accepting this upload</button></details>}</div>
    <p role="status" aria-live="polite" className="text-sm leading-6 text-slate-700">{message}</p>
  </section>
}
