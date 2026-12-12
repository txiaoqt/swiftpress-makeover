'use server'
import { parsePhotoConfiguration } from '../../../../lib/order/registered-customer-photo-print'
import { manualAnalysisComplete } from '../../../../lib/staff/manual-workflow'

import { unstable_rethrow } from 'next/navigation'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { getManualDraft, isManualDraftId } from '../../../../lib/staff/manual-drafts'
import { manualRecord, type ManualActionResult, type ManualDocumentPage } from '../../../../lib/staff/manual-contract'
import { manualRpc, manualFileContractsForStaff, readManualFiles, validateManualFile, proceedManualAnalysis,recoverManualAnalysis, readManualConfiguration, manualCost, manualPaymentReview, manualLockedConfigurationReview, requireManualOutcome } from '../../../../lib/staff/manual-operations'
import { manualLinkForStaff } from '../../../../lib/staff/manual-link-server'

async function staff<T>(operation:()=>Promise<T>):Promise<ManualActionResult<T>> {
  await requireBranchAdmin()
  try { return {ok:true,value:await operation()} } catch(error) { unstable_rethrow(error); return {ok:false,message:error instanceof Error?error.message:'Manual operation unavailable.'} }
}
export async function readManualFilesAction(id:string) { return staff(()=>readManualFiles(id)) }
export async function issueManualFileAction(id:string,name:string,mime:string,size:number) {
  return staff(async()=>{const r=await (await manualFileContractsForStaff(id)).issueDirect(name,mime,size);if(r.status!=='available')throw new Error('Shared Manual upload admission is not installed.');return r.value})
}
export async function registerManualFileAction(id:string,attemptId:string) {
  return staff(async()=>{
    const r=await (await manualFileContractsForStaff(id)).register(attemptId)
    if(r.status!=='available')throw new Error('Protected registration is not installed.')
    if(typeof r.value.file_id!=='string'||!isManualDraftId(r.value.file_id))throw new Error('Registration could not be confirmed.')
    // Validation failure cannot turn a confirmed registration into a lost upload.
    try { await validateManualFile(id,r.value.file_id) } catch(error) { unstable_rethrow(error) /* protected status/recovery remains available */ }
    return r.value
  })
}
export async function recoverManualFilesAction(id:string) {
  return staff(async()=>{
    const r=await (await manualFileContractsForStaff(id)).recover()
    if(r.status!=='available')throw new Error('Protected upload recovery is not installed.')
    if(typeof r.value.file_id==='string'&&isManualDraftId(r.value.file_id)){
      try { await validateManualFile(id,r.value.file_id) } catch(error) { unstable_rethrow(error) }
    }
    return r.value
  })
}
export async function cancelManualUploadAction(id:string,attemptId:string) {
  return staff(async()=>{const r=await (await manualFileContractsForStaff(id)).cancel(attemptId);if(r.status!=='available')throw new Error('Protected upload cancellation is not installed.');return r.value})
}
export async function validateManualFileAction(id:string,fileId:string) { return staff(()=>validateManualFile(id,fileId)) }
export async function readManualLinkAction(id:string) { return staff(()=>manualLinkForStaff(id,false)) }
export async function issueManualLinkAction(id:string) {
  return staff(async()=>{
    const link=await manualLinkForStaff(id,true)
    if(!link)throw new Error('Temporary upload access unavailable.')
    return link
  })
}
export async function requestManualAnalysisAction(id:string) { return staff(()=>proceedManualAnalysis(id)) }
export async function readManualConfigurationAction(id:string) { return staff(async()=>{
  const configuration=await readManualConfiguration(id)
  const pages:ManualDocumentPage[]=[] // Lamination is retired; preferences do not depend on analysis pages.
  if(!Array.isArray(pages)||pages.some(p=>!manualRecord(p)||!isManualDraftId(p.file_id)||!Number.isSafeInteger(p.page_number)||Number(p.page_number)<1||typeof p.is_blank!=='boolean'))throw new Error('Invalid trusted document page contract.')
  return {configuration,pages:pages as ManualDocumentPage[]}
}) }
export async function saveManualConfigurationAction(id:string,configuration:Record<string,unknown>) {
  return staff(async()=>{
    if(!isManualDraftId(id)||!manualRecord(configuration)||JSON.stringify(configuration).length>128_000)throw new Error('Invalid service configuration.')
    const keys=['paper_size','paper_stock','quantity','finishing_code','folder_quantity','lamination_targets','book_title_line_count','book_name_count','mode','option_code','material','add_ons','name_to_display']
    const c:Record<string,unknown>={}
    for(const key of keys)if(Object.hasOwn(configuration,key))c[key]=configuration[key]
    if(c.finishing_code==='lamination')throw new Error('Lamination is no longer available.')
    if(typeof configuration.expectedRevision==='string'){
      const saved=await manualRpc('manual_photo_preferences',{p_submission_id:id,p_preferences:{mode:c.mode,option_code:c.option_code,material:c.material,quantity:c.quantity,add_ons:c.add_ons,name_to_display:c.name_to_display},p_expected_revision:configuration.expectedRevision})
      const parsed=parsePhotoConfiguration(saved)
      if(!parsed||parsed.submission_id!==id||parsed.photo_preferences_version!==1)throw new Error('Photo preferences could not be verified.')
      return null // Photo quotation completes separately once current validation is ready.
    }else await manualRpc('set_manual_service_configuration',{p_submission_id:id,p_configuration:c})
    const files=await readManualFiles(id)
    const {draft}=await getManualDraft(id)
    if(draft?.serviceCode==='photo_print'?!files.length||files.some(file=>file.validationStatus!=='valid'):!manualAnalysisComplete(files))return null
    return manualCost(id,'calculate')
  })
}
export async function readManualCostAction(id:string) { return staff(()=>manualCost(id,'preview')) }
export async function lockManualQuoteAction(id:string) { return staff(()=>manualCost(id,'lock')) }
export async function readManualPaymentAction(id:string) { return staff(()=>manualPaymentReview(id)) }
export async function readManualLockedConfigurationAction(id:string) {
  return staff(async()=>{
    const {draft}=await getManualDraft(id)
    if(!draft||draft.status!=='payment_pending'||!draft.configurationLockedAt)throw new Error('Locked Manual draft is unavailable.')
    return manualLockedConfigurationReview(id,draft.serviceCode,await manualPaymentReview(id))
  })
}
export async function confirmManualPaymentAction(id:string,requestId:string,method:'cash'|'gcash_counter',verified:boolean,fingerprint:string) {
  return staff(async()=>requireManualOutcome(await manualRpc('confirm_manual_counter_order',{
    p_submission_id:id,p_request_id:requestId,p_method:method,p_verified:verified,p_quote_fingerprint:fingerprint,
  })))
}
export async function closeManualDraftAction(id:string,requestId:string) {
  return staff(async()=>{
    if(!isManualDraftId(id)||!isManualDraftId(requestId))throw new Error('Invalid explicit closure request.')
    let r:unknown
    try { r=await manualRpc('close_unpaid_manual_submission',{p_submission_id:id,p_request_id:requestId}) }
    catch(error) {
      // A lost response or another authorized tab may already have closed it.
      // Reconcile through the branch-scoped reader; never replay with a new ID.
      const {draft}=await getManualDraft(id)
      if(draft?.status==='expired')return {closedAt:null}
      throw error
    }
    if(!manualRecord(r)||r.submission_id!==id||r.status!=='expired'||r.reason!=='abandoned'||typeof r.closed_at!=='string'||!Number.isFinite(Date.parse(r.closed_at)))throw new Error('Terminal outcome is uncertain. Refresh this draft before retrying.')
    return {closedAt:r.closed_at}
  })
}

export async function recoverManualAnalysisAction(id:string, queuedOnly = false) {
  const result = await staff(()=>recoverManualAnalysis(id, queuedOnly))
  return result.ok && result.value === true
}

export async function calculateManualCostAction(id:string) { return staff(()=>manualCost(id,'calculate')) }
