import { readPhotoPreferences } from '../order/photo-preferences'
import 'server-only'

import { requireBranchAdmin } from '../auth/branch-admin'
import { createManualFileContracts } from '../files/manual-upload-server'
import { analyzeRegisteredCustomerFile } from '../order/registered-customer-analyzer-client'
import { parseBwPrintConfiguration, parseBwCostPreview } from '../order/registered-customer-bw-print'
import { parseColoredPrintConfiguration, parseColoredCostPreview } from '../order/registered-customer-colored-print'
import { parseRegisteredCustomerBookBindingConfiguration } from '../order/registered-customer-book-binding-configuration'
import { parseBookBindingCostPreview } from '../order/registered-customer-book-binding-cost'
import { parsePhotoConfiguration, parsePhotoCostPreview } from '../order/registered-customer-photo-print'
import { getManualDraft, isManualDraftId } from './manual-drafts'
import { manualRecord, parseManualFiles, parseManualPaymentReview, parseManualLockedReview, type ManualConfiguration, type ManualCost, type ManualLockedReview, type ManualPaymentReview } from './manual-contract'
import { validateRegisteredManualFile } from './manual-validation'
import { manualAnalysisComplete, manualFilesValidated } from './manual-workflow'
import { readWithRecovery } from '../backend/read-recovery'

import { finishingSaveError } from '../order/finishing-semantics'

export class ManualContractUnavailable extends Error {}
export async function manualRpc(name: string, args: Record<string, unknown>): Promise<unknown> {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = name === 'get_manual_service_configuration' || name === 'get_manual_document_pages'
    ? await readWithRecovery(name, () => supabase.rpc(name,args))
    : await supabase.rpc(name,args)
  if (error) {
    if (name === 'set_manual_service_configuration') {
      const stockMessage = finishingSaveError(error.message)
      if (stockMessage) throw new Error(stockMessage)
    }
    if (name === 'get_manual_service_configuration' || name === 'get_manual_document_pages') {
      // Deliberately exclude SQL messages, request arguments and user/file IDs.
      console.error('Manual configuration read failed', { operation: name, code: error.code ?? 'unknown' })
    }
    if (error.code === 'PGRST202' || error.code === '42883') throw new ManualContractUnavailable('This protected Manual operation is not installed.')
    if (error.code === '42501') throw new Error('Manual access is unavailable. Your branch authority may have changed.')
    if (error.code === 'PT409') throw new Error('The protected state changed. Refresh or reconcile the existing result before retrying.')
    if (name === 'get_manual_service_configuration') throw new Error('Service configuration could not be loaded. Your files have been kept; try again or ask for assistance.')
    if (name === 'get_manual_document_pages') throw new Error('Verified document pages could not be loaded. Configuration cannot continue safely; your files have been kept.')
    throw new Error('The protected Manual operation could not be completed. Review the current state before retrying.')
  }
  return data
}
export async function manualFileContractsForStaff(submissionId: string) {
  if (!isManualDraftId(submissionId)) throw new Error('Invalid Manual draft identity.')
  const { supabase, branchId } = await requireBranchAdmin()
  return createManualFileContracts(async (name,args) => { const r=await supabase.rpc(name,args); return {data:r.data,error:r.error} },submissionId,branchId)
}
export async function readManualFiles(submissionId: string) {
  const parsed=parseManualFiles(await manualRpc('get_manual_processing_state',{p_submission_id:submissionId}),submissionId)
  if (!parsed) throw new Error('Invalid Manual processing contract.')
  return parsed
}
export async function validateManualFile(submissionId: string,fileId: string) {
  if (!isManualDraftId(fileId)) throw new Error('Invalid file identity.')
  const before=await readManualFiles(submissionId)
  const file=before.find(f=>f.id===fileId)
  if (!file) throw new Error('File is unavailable in this Manual draft.')
  if (file.validationStatus !== 'pending') return before
  await validateRegisteredManualFile(fileId)
  const after=await readManualFiles(submissionId)
  if (!after.some(f=>f.id===fileId)) throw new Error('File authority changed during validation.')
  return after
}
export async function proceedManualAnalysis(submissionId: string) {
  const {draft}=await getManualDraft(submissionId)
  if (!draft || draft.status!=='draft' || draft.configurationLockedAt || draft.serviceCode==='photo_print') throw new Error('Document analysis is unavailable for this order.')
  const before=await readManualFiles(submissionId)
  if (!manualFilesValidated(before)) throw new Error('Every uploaded file must pass validation before you proceed.')
  if (manualAnalysisComplete(before)) return {files:before,notice:null}
  if (before.some(file=>file.analysisStatus==='failed')) throw new Error('Document analysis failed. Review the affected file before continuing; ask for assistance if it cannot be recovered.')
  // The UI may auto-dispatch after validation; the protected request remains idempotent.
  // The canonical admission is idempotent and serializes with Leave/locking.
  if (before.some(file=>file.analysisStatus===null)) await manualRpc('request_manual_file_analysis',{p_submission_id:submissionId})
  const queued=await readManualFiles(submissionId)
  const accepted=await Promise.all(queued.filter(file=>file.analysisStatus==='queued').map(file=>analyzeRegisteredCustomerFile(file.id)))
  const files=await readManualFiles(submissionId)
  return {files,notice:accepted.some(result=>!result.available)?'Analysis could not be confirmed for every document. Check the current status before using analysis recovery.':null}
}
export async function readManualConfiguration(submissionId: string): Promise<ManualConfiguration> {
  const { draft }=await getManualDraft(submissionId)
  if (!draft) throw new Error('Manual draft unavailable.')
  if (draft.configurationLockedAt) throw new Error('The quotation is locked. Return to Payment to continue.')
  const files=await readManualFiles(submissionId)
  if (draft.serviceCode!=='photo_print'&&!manualFilesValidated(files)) throw new Error('Complete file validation before configuring this order.')
  let data:unknown
  if(draft.serviceCode==='photo_print'){
    const {supabase}=await requireBranchAdmin()
    const result=await readPhotoPreferences({rpc:(name,args)=>name==='get_manual_service_configuration'?readWithRecovery(name,()=>supabase.rpc(name,args)):supabase.rpc(name,args)},'manual',{p_submission_id:submissionId})
    if(result.error)throw new Error('Photo preferences could not be loaded. Retry without uploading again.')
    data=result.data
  }else data=await manualRpc('get_manual_service_configuration',{p_submission_id:submissionId})
  const parsed=draft.serviceCode==='bw_print'?parseBwPrintConfiguration(data):draft.serviceCode==='colored_print'?parseColoredPrintConfiguration(data):draft.serviceCode==='book_binding'?parseRegisteredCustomerBookBindingConfiguration(data):parsePhotoConfiguration(data)
  if (!parsed || parsed.submission_id!==submissionId) throw new Error('Invalid Manual service configuration contract.')
  return parsed
}
export async function manualCost(submissionId: string,operation:'calculate'|'preview'|'lock'): Promise<ManualCost> {
  const {draft}=await getManualDraft(submissionId)
  if (!draft) throw new Error('Manual draft unavailable.')
  const data=await manualRpc('get_manual_cost_summary',{p_submission_id:submissionId,p_operation:operation})
  const parsed=draft.serviceCode==='bw_print'?parseBwCostPreview(data):draft.serviceCode==='colored_print'?parseColoredCostPreview(data):draft.serviceCode==='book_binding'?parseBookBindingCostPreview(data):parsePhotoCostPreview(data)
  if (!parsed || parsed.submission_id!==submissionId) throw new Error('Invalid authoritative Manual Cost Summary.')
  return {locked:parsed.is_locked,total:parsed.total_amount,items:parsed.cost_items.map(item=>({id:String(item.id),description:item.description,quantity:item.quantity,amount:item.line_amount}))}
}
export async function manualPaymentReview(submissionId: string) {
  const parsed=parseManualPaymentReview(await manualRpc('get_manual_payment_review',{p_submission_id:submissionId}),submissionId)
  if (!parsed) throw new Error('Invalid Manual payment review.')
  return parsed
}
/** Explicit deployment capability: absence keeps the pre-contract payment path usable. */
export async function manualLockedConfigurationReview(submissionId:string,serviceCode:string,review:ManualPaymentReview):Promise<ManualLockedReview|null> {
  if(process.env.MANUAL_LOCKED_CONFIGURATION_REVIEW_ENABLED!=='true'||review.state!=='awaiting_payment')return null
  const {supabase,branchId}=await requireBranchAdmin()
  const {data,error}=await supabase.rpc('get_manual_locked_configuration_review',{p_submission_id:submissionId})
  if(error){
    if(error.code==='PGRST202'||error.code==='42883')return null
    throw new Error('Locked Manual configuration could not be verified. Review the current draft before continuing.')
  }
  const parsed=parseManualLockedReview(data,submissionId,branchId,serviceCode,review.fingerprint,review.amount)
  if(!parsed)throw new Error('Locked Manual configuration is inconsistent with the payment review.')
  return parsed
}
export function requireManualOutcome(value: unknown): {orderId:string;paymentId:string} {
  if (!manualRecord(value) || typeof value.order_id!=='string' || !isManualDraftId(value.order_id) || typeof value.payment_id!=='string' || !isManualDraftId(value.payment_id) || typeof value.already_confirmed!=='boolean') throw new Error('Confirmation outcome is uncertain. Reconcile the existing receipt before retrying.')
  return {orderId:value.order_id,paymentId:value.payment_id}
}

export async function recoverManualAnalysis(submissionId: string, queuedOnly = false) {
  const { draft } = await getManualDraft(submissionId)
  if (!draft || draft.status !== 'draft' || draft.configurationLockedAt || draft.serviceCode === 'photo_print') return
  const files = await readManualFiles(submissionId)
  if (!manualFilesValidated(files) || files.some(file => file.analysisStatus === 'failed')) return
  if (!queuedOnly && files.some(file => file.analysisStatus === null)) {
    const result = await proceedManualAnalysis(submissionId)
    return result.files.length > 0 && result.files.every(file => file.analysisStatus !== null)
  }
  await Promise.all(files.filter(file => file.analysisStatus === 'queued' || (!queuedOnly && file.analysisStatus === 'processing'))
    .map(file => analyzeRegisteredCustomerFile(file.id)))
}
