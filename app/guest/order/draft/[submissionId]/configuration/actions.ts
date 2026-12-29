'use server'
import { finishingSaveError } from '@/lib/order/finishing-semantics'

import { isPhysicalFinishing } from '@/lib/order/finishing-semantics'

import { redirect } from '@/web/nav'
import { readGuestCredentials } from '../../../../../../lib/auth/guest-session'
import { isBookBindingPaperSize, postgresIntegerMaximum, postgresSmallintMaximum } from '../../../../../../lib/order/registered-customer-book-binding-configuration'
import { parseBookBindingCostPreview } from '../../../../../../lib/order/registered-customer-book-binding-cost'
import {isBwPaperSize,parseBwCostPreview,parseBwPrintConfiguration} from '../../../../../../lib/order/registered-customer-bw-print'
import {isColoredPaperSize,isColoredPaperStock,isValidColoredStockSize,parseColoredCostPreview,parseColoredPrintConfiguration} from '../../../../../../lib/order/registered-customer-colored-print'
import {isValidPhotoAddOnSelection,parsePhotoConfiguration,parsePhotoCostPreview,type PhotoAddOnCode,type PhotoMaterial,type PhotoMode} from '../../../../../../lib/order/registered-customer-photo-print'
import { createAdminClient } from '../../../../../../lib/supabase/admin'

function analysisPending(error: {code?:string;message?:string}|null) { return error?.code === '55000' && ['SwiftPress B&W analysis is incomplete','SwiftPress Colored analysis is incomplete','SwiftPress Book Binding analysis is incomplete'].includes(error.message ?? '') }

export type GuestBookBindingState={status:'idle'|'error';message:string;errors?:Record<string,string>}
export type GuestBwPrintState={status:'idle'|'error';message:string}
export type GuestServiceConfigurationState={status:'idle'|'error';message:string}
export type GuestInlineConfigurationResult = {status:'error';message:string;errors?:Record<string,string>} | {status:'accepted';message:''} | {status:'session-ended';message:''}
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
function integer(value:FormDataEntryValue|null){if(typeof value!=='string'||!/^(0|[1-9][0-9]*)$/.test(value))return null;const n=Number(value);return Number.isSafeInteger(n)?n:null}
function laminationTargets(formData:FormData,copies:number){
  const targets:Array<{file_id:string;page_number:number;quantity:number}>=[]
  const keys=new Set<string>()
  for(const [key,value] of formData.entries()){
    if(!key.startsWith('lamination_quantity:'))continue
    const parts=key.split(':')
    const page=integer(parts[2]??null),count=integer(value)
    if(parts.length!==3||!uuid.test(parts[1])||page===null||page<1||count===null||count<1||count>copies||keys.has(key))return null
    keys.add(key);targets.push({file_id:parts[1],page_number:page,quantity:count})
  }
  return targets
}
function laminationError(message:string|undefined){
  const stockMessage = finishingSaveError(message)
  if (stockMessage) return stockMessage
  if(message?.includes('Lamination targets must be printable'))return 'Blank pages are skipped and cannot be selected for lamination.'
  if(message?.includes('Lamination quantity is invalid'))return 'Lamination quantity must be a whole number from 1 through Copies.'
  if(message?.includes('Lamination target analysis is unavailable')||message?.includes('Lamination targets are invalid'))return 'This page is not currently available for lamination. Refresh the analysis results and try again.'
  return null
}

async function mutateGuestBookBindingConfiguration(submissionId:string,formData:FormData):Promise<GuestInlineConfigurationResult>{
  if(!uuid.test(submissionId)) return {status:'error',message:'This Guest order is unavailable.'}
  const paper=formData.get('paper_size'),quantity=integer(formData.get('quantity')),titles=integer(formData.get('book_title_line_count')),names=integer(formData.get('book_name_count'))
  const errors:Record<string,string>={}
  if(!isBookBindingPaperSize(paper))errors.paper_size='Select a paper size.'
  if(quantity===null||quantity<1||quantity>postgresIntegerMaximum)errors.quantity='Enter a valid whole-number copy quantity.'
  if(titles===null||titles<0||titles>postgresSmallintMaximum)errors.book_title_line_count='Enter a valid title-line count.'
  if(names===null||names<0||names>postgresSmallintMaximum)errors.book_name_count='Enter a valid name count.'
  if(Object.keys(errors).length)return {status:'error',message:'Review the highlighted fields.',errors}
  const credentials=await readGuestCredentials();if(!credentials)return {status:'session-ended',message:''}
  const admin=createAdminClient()
  const saved=await admin.rpc('set_guest_book_binding_configuration',{p_session_id:credentials.sessionId,p_access_token:credentials.token,p_submission_id:submissionId,p_paper_size:paper,p_quantity:quantity,p_book_title_line_count:titles,p_book_name_count:names})
  if(saved.error?.code==='28000')return {status:'session-ended',message:''}
  if(saved.error)return {status:'error',message:'Configuration could not be saved. Please try again.'}
  const cost=await admin.rpc('calculate_guest_book_binding_cost',{p_session_id:credentials.sessionId,p_access_token:credentials.token,p_submission_id:submissionId})
  if(analysisPending(cost.error))return {status:'accepted',message:''}
  if(cost.error)return {status:'error',message:'Configuration was saved, but the authoritative cost could not be calculated.'}
  return {status:'accepted',message:''}
}

async function mutateGuestColoredPrintConfiguration(submissionId:string,formData:FormData):Promise<GuestInlineConfigurationResult>{
  if(!uuid.test(submissionId))return{status:'error',message:'This Guest order is unavailable.'}
  if(formData.get('finishing_capability')==='physical'&&formData.get('finishing_code')==='folder')return{status:'error',message:'Choose Short or Long for Folder before continuing.'}
  const paper=formData.get('paper_size'),stockRaw=formData.get('paper_stock'),stock=stockRaw===''?null:stockRaw,quantity=integer(formData.get('quantity')),finishing=formData.get('finishing_code'),folderRaw=formData.get('folder_quantity'),folder=folderRaw===null||folderRaw===''?null:integer(folderRaw)
  if(!isColoredPaperSize(paper)||(stock!==null&&!isColoredPaperStock(stock))||!isValidColoredStockSize(stock,paper)||quantity===null||quantity<1||quantity>postgresIntegerMaximum||typeof finishing!=='string'||!['none','staple','folder','folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'].includes(finishing)||((finishing === 'folder' || isPhysicalFinishing(finishing))&&(folder===null||folder<1))||(!(finishing === 'folder' || isPhysicalFinishing(finishing))&&folder!==null))return{status:'error',message:'Review the Colored Print preferences and try again.'}
  const targets=laminationTargets(formData,quantity)
  if(targets===null)return{status:'error',message:'Lamination quantity must be a whole number from 1 through Copies.'}
  if((finishing==='lamination')!==(targets.length>0))return{status:'error',message:'Select a page to laminate.'}
  const credentials=await readGuestCredentials();if(!credentials)return {status:'session-ended',message:''};const admin=createAdminClient();const args={p_session_id:credentials.sessionId,p_access_token:credentials.token,p_submission_id:submissionId}
  const saved=await admin.rpc('set_guest_colored_print_configuration',{...args,p_paper_size:paper,p_paper_stock:stock,p_quantity:quantity,p_finishing_code:finishing,p_folder_quantity:folder,p_lamination_targets:targets})
  if(saved.error?.code==='28000')return {status:'session-ended',message:''};const targetError=laminationError(saved.error?.message);if(targetError)return{status:'error',message:targetError};if(saved.error||!parseColoredPrintConfiguration(saved.data))return{status:'error',message:'Colored Print preferences could not be saved.'}
  const cost=await admin.rpc('calculate_guest_colored_print_cost',args);if(cost.error?.code==='28000')return {status:'session-ended',message:''};if(analysisPending(cost.error))return {status:'accepted',message:''};if(cost.error||!parseColoredCostPreview(cost.data))return{status:'error',message:'Preferences were saved, but the trusted cost could not be calculated.'};return {status:'accepted',message:''}
}

export async function saveGuestPhotoPrintConfiguration(submissionId:string,input:{expectedRevision?:string;mode:PhotoMode;optionCode:string;material:PhotoMaterial|null;quantity:number;addOns:PhotoAddOnCode[];nameToDisplay:string|null}){
  if(!uuid.test(submissionId)||!['package','loose_print'].includes(input.mode)||!Number.isSafeInteger(input.quantity)||input.quantity<1||!isValidPhotoAddOnSelection(input.addOns))return{status:'error' as const,message:'Review the Photo Print preferences and try again.'}
  const credentials=await readGuestCredentials();if(!credentials)redirect('/guest/session-ended');const admin=createAdminClient();const args={p_session_id:credentials.sessionId,p_access_token:credentials.token,p_submission_id:submissionId}
  const saved=await admin.rpc(input.expectedRevision?'guest_photo_preferences':'set_guest_photo_print_configuration',input.expectedRevision?{...args,p_expected_revision:input.expectedRevision,p_preferences:{mode:input.mode,option_code:input.optionCode,material:input.material,quantity:input.quantity,add_ons:input.addOns,name_to_display:input.nameToDisplay}}:{...args,p_mode:input.mode,p_option_code:input.optionCode,p_material:input.material,p_quantity:input.quantity,p_add_ons:input.addOns,p_name_to_display:input.nameToDisplay})
  if(saved.error?.code==='28000')redirect('/guest/session-ended');if(saved.error||!parsePhotoConfiguration(saved.data)||parsePhotoConfiguration(saved.data)?.submission_id!==submissionId||(input.expectedRevision&&parsePhotoConfiguration(saved.data)?.photo_preferences_version!==1))return{status:'error' as const,message:saved.error?.code==='PT409'?'Photo preferences changed in another tab. Reload this draft before saving again.':'Photo Print preferences could not be saved.'}
  if(input.expectedRevision||parsePhotoConfiguration(saved.data)?.file?.validation_status!=='valid')return{status:'success' as const,reviewPath:`/guest/order/draft/${submissionId}/review`}
  const cost=await admin.rpc('calculate_guest_photo_print_cost',args);if(cost.error?.code==='28000')redirect('/guest/session-ended');if(cost.error||!parsePhotoCostPreview(cost.data))return{status:'error' as const,message:'Preferences were saved, but the trusted cost could not be calculated.'};return{status:'success' as const,reviewPath:`/guest/order/draft/${submissionId}/review`}
}

async function mutateGuestBwPrintConfiguration(submissionId:string,formData:FormData):Promise<GuestInlineConfigurationResult>{
  if(!uuid.test(submissionId))return{status:'error',message:'This Guest order is unavailable.'}
  if(formData.get('finishing_capability')==='physical'&&formData.get('finishing_code')==='folder')return{status:'error',message:'Choose Short or Long for Folder before continuing.'}
  const paper=formData.get('paper_size'),quantity=integer(formData.get('quantity')),finishing=formData.get('finishing_code'),folderRaw=formData.get('folder_quantity')
  const folder=folderRaw===null||folderRaw===''?null:integer(folderRaw)
  if(!isBwPaperSize(paper)||quantity===null||quantity<1||quantity>postgresIntegerMaximum||typeof finishing!=='string'||!['none','staple','folder','folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'].includes(finishing))return{status:'error',message:'Review the B&W Print preferences and try again.'}
  if(((finishing === 'folder' || isPhysicalFinishing(finishing))&&(folder===null||folder<1||folder>postgresIntegerMaximum))||(!(finishing === 'folder' || isPhysicalFinishing(finishing))&&folder!==null))return{status:'error',message:'Enter a valid Folder quantity.'}
  const targets=laminationTargets(formData,quantity)
  if(targets===null)return{status:'error',message:'Lamination quantity must be a whole number from 1 through Copies.'}
  if((finishing==='lamination')!==(targets.length>0))return{status:'error',message:'Select valid Lamination pages and quantities.'}
  const credentials=await readGuestCredentials();if(!credentials)return {status:'session-ended',message:''}
  const admin=createAdminClient()
  const saved=await admin.rpc('set_guest_bw_print_configuration',{p_session_id:credentials.sessionId,p_access_token:credentials.token,p_submission_id:submissionId,p_paper_size:paper,p_quantity:quantity,p_finishing_code:finishing,p_folder_quantity:folder,p_lamination_targets:targets})
  if(saved.error?.code==='28000')return {status:'session-ended',message:''}
  const targetError=laminationError(saved.error?.message)
  if(targetError)return{status:'error',message:targetError}
  if(saved.error||!parseBwPrintConfiguration(saved.data))return{status:'error',message:'B&W preferences could not be saved. Please try again.'}
  const cost=await admin.rpc('calculate_guest_bw_print_cost',{p_session_id:credentials.sessionId,p_access_token:credentials.token,p_submission_id:submissionId})
  if(cost.error?.code==='28000')return {status:'session-ended',message:''}
  if(analysisPending(cost.error))return {status:'accepted',message:''}
  if(cost.error||!parseBwCostPreview(cost.data))return{status:'error',message:'Preferences were saved, but the trusted cost could not be calculated.'}
  return {status:'accepted',message:''}
}

/** Legacy navigation and inline presentation share the same protected mutation. */
export async function saveGuestBookBindingConfiguration(submissionId:string,_previous:GuestBookBindingState,formData:FormData):Promise<GuestBookBindingState>{
  const result=await mutateGuestBookBindingConfiguration(submissionId,formData)
  if(result.status==='session-ended')redirect('/guest/session-ended')
  if(result.status==='accepted')redirect(`/guest/order/draft/${submissionId}/review`)
  return result
}

export async function saveGuestBookBindingConfigurationInline(submissionId:string,formData:FormData):Promise<GuestInlineConfigurationResult>{
  return mutateGuestBookBindingConfiguration(submissionId,formData)
}

/** Legacy navigation and inline presentation share the same protected mutation. */
export async function saveGuestColoredPrintConfiguration(submissionId:string,_previous:GuestServiceConfigurationState,formData:FormData):Promise<GuestServiceConfigurationState>{
  const result=await mutateGuestColoredPrintConfiguration(submissionId,formData)
  if(result.status==='session-ended')redirect('/guest/session-ended')
  if(result.status==='accepted')redirect(`/guest/order/draft/${submissionId}/review`)
  return result
}

export async function saveGuestColoredPrintConfigurationInline(submissionId:string,formData:FormData):Promise<GuestInlineConfigurationResult>{
  return mutateGuestColoredPrintConfiguration(submissionId,formData)
}

/** Legacy navigation and inline presentation share the same protected mutation. */
export async function saveGuestBwPrintConfiguration(submissionId:string,_previous:GuestBwPrintState,formData:FormData):Promise<GuestBwPrintState>{
  const result=await mutateGuestBwPrintConfiguration(submissionId,formData)
  if(result.status==='session-ended')redirect('/guest/session-ended')
  if(result.status==='accepted')redirect(`/guest/order/draft/${submissionId}/review`)
  return result
}

export async function saveGuestBwPrintConfigurationInline(submissionId:string,formData:FormData):Promise<GuestInlineConfigurationResult>{
  return mutateGuestBwPrintConfiguration(submissionId,formData)
}

export async function completeGuestDocumentQuote(submissionId:string,service:string):Promise<boolean> {
  if(!uuid.test(submissionId)||!['bw_print','colored_print','book_binding'].includes(service))return false
  const credentials=await readGuestCredentials();if(!credentials)return false
  const result=await createAdminClient().rpc(`calculate_guest_${service}_cost`,{p_session_id:credentials.sessionId,p_access_token:credentials.token,p_submission_id:submissionId})
  if(result.error)return false
  const quote=service==='bw_print'?parseBwCostPreview(result.data):service==='colored_print'?parseColoredCostPreview(result.data):parseBookBindingCostPreview(result.data)
  return !!quote&&quote.submission_id===submissionId&&quote.service.code===service
}

export async function completeGuestPhotoQuote(id:string):Promise<boolean>{
  if(!uuid.test(id))return false
  const credentials=await readGuestCredentials();if(!credentials)return false
  const admin=createAdminClient(),args={p_submission_id:id,p_session_id:credentials.sessionId,p_access_token:credentials.token}
  const r=await admin.rpc('get_guest_photo_print_configuration',args),c=!r.error&&parsePhotoConfiguration(r.data)
  if(!c||!c.selected_option_code||c.file?.validation_status!=='valid')return false
  const result=await admin.rpc('calculate_guest_photo_print_cost',args)
  return !result.error&&!!parsePhotoCostPreview(result.data)
}
