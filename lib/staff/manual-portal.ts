import 'server-only'
import { createAdminClient } from '../supabase/admin'
import { createManualFileContracts } from '../files/manual-upload-server'
import { manualRecord, manualUuid } from './manual-contract'
import { validateRegisteredManualFile } from './manual-validation'

export const manualPortalCookie = 'sp_manual_upload'
export const manualPortalHeaders = { 'Cache-Control':'no-store, max-age=0', 'Referrer-Policy':'no-referrer', 'X-Content-Type-Options':'nosniff' }
export async function readManualPortalBody(request:Request):Promise<Record<string,unknown>> {
  const url=new URL(request.url)
  if(url.protocol!=='https:'&&!['localhost','127.0.0.1','[::1]'].includes(url.hostname))throw new Error('Secure portal transport required.')
  if(request.headers.get('origin')!==new URL(request.url).origin || !request.headers.get('content-type')?.startsWith('application/json'))throw new Error('Invalid portal request.')
  const reader=request.body?.getReader();if(!reader)throw new Error('Invalid portal request.')
  let size=0;const chunks:Uint8Array[]=[]
  try { for(;;){const part=await reader.read();if(part.done)break;size+=part.value.length;if(size>2048){await reader.cancel();throw new Error('Invalid portal request.')}chunks.push(part.value)} } finally {reader.releaseLock()}
  const data:unknown=JSON.parse(new TextDecoder().decode(Buffer.concat(chunks)))
  if(!manualRecord(data))throw new Error('Invalid portal request.')
  return data
}
export async function manualPortalScope(capabilityId:string,token:string) {
  if(!manualUuid.test(capabilityId)||!/^[0-9a-f]{64}$/.test(token))throw new Error('Upload access unavailable.')
  const admin=createAdminClient()
  const {data,error}=await admin.rpc('resolve_manual_upload_link',{p_capability_id:capabilityId,p_token:token})
  if(error||!manualRecord(data)||Object.keys(data).sort().join(',')!=='branch_id,expires_at,submission_id'||typeof data.submission_id!=='string'||!manualUuid.test(data.submission_id)||typeof data.branch_id!=='string'||!manualUuid.test(data.branch_id)||typeof data.expires_at!=='string'||!Number.isFinite(Date.parse(data.expires_at)))throw new Error('Upload access is expired, revoked or unavailable.')
  return {admin,submissionId:data.submission_id,branchId:data.branch_id,expiresAt:data.expires_at}
}
export async function manualPortalOperation(capabilityId:string,token:string,body:Record<string,unknown>) {
  const {admin,submissionId,branchId}=await manualPortalScope(capabilityId,token)
  const contracts=createManualFileContracts(async(name,args)=>{const r=await admin.rpc(name,args);return {data:r.data,error:r.error}},submissionId,branchId)
  switch(body.operation){
    case 'context': {
      const r=await admin.rpc('get_manual_link_upload_context',{p_capability_id:capabilityId,p_token:token})
      if(r.error||!manualRecord(r.data)||r.data.submission_id!==submissionId||r.data.branch_id!==branchId||!Array.isArray(r.data.allowed_extensions)||!r.data.allowed_extensions.every((x:unknown)=>typeof x==='string')||!Number.isSafeInteger(r.data.maximum_file_size_bytes))throw new Error('Upload access unavailable.')
      return {submissionId,branchId,extensions:r.data.allowed_extensions as string[],maximumBytes:r.data.maximum_file_size_bytes as number,expiresAt:r.data.expires_at}
    }
    case 'issue': {
      if(typeof body.name!=='string'||typeof body.mime!=='string'||typeof body.size!=='number')throw new Error('Invalid file declaration.')
      const r=await contracts.issueFromLink(capabilityId,token,body.name,body.mime,body.size)
      if(r.status!=='available')throw new Error('Shared upload admission unavailable.')
      return r.value
    }
    case 'register': {
      if(typeof body.attemptId!=='string')throw new Error('Invalid upload identity.')
      const r=await contracts.registerFromLink(capabilityId,token,body.attemptId)
      if(r.status!=='available')throw new Error('Upload registration unavailable.')
      const fileId=r.value.file_id
      if(typeof fileId!=='string'||!manualUuid.test(fileId))throw new Error('Upload registration unavailable.')
      // Only the file identity returned by protected capability registration
      // reaches the trusted Validator; no validate operation is exposed here.
      const validation=await validateRegisteredManualFile(fileId)
      return {registered:true,validation}
    }
    case 'recover': {
      const r=await contracts.recoverFromLink(capabilityId,token)
      if(r.status!=='available')throw new Error('Upload recovery unavailable.')
      const fileId=r.value.file_id
      const registered=typeof fileId==='string'&&manualUuid.test(fileId)
      const validation=registered?await validateRegisteredManualFile(fileId as string):null
      return {registered,validation}
    }
    case 'cancel': {
      if(typeof body.attemptId!=='string')throw new Error('Invalid upload identity.')
      const r=await contracts.cancelFromLink(capabilityId,token,body.attemptId)
      if(r.status!=='available')throw new Error('Upload cancellation unavailable.')
      return {adoptionClosed:r.value}
    }
    default:throw new Error('Invalid portal operation.')
  }
}
