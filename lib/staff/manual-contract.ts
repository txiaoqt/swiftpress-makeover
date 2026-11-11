import type { BwPrintConfiguration } from '../order/registered-customer-bw-print'
import type { ColoredPrintConfiguration } from '../order/registered-customer-colored-print'
import type { RegisteredCustomerBookBindingConfiguration } from '../order/registered-customer-book-binding-configuration'
import type { PhotoConfiguration } from '../order/registered-customer-photo-print'

export type ManualConfiguration = BwPrintConfiguration | ColoredPrintConfiguration | RegisteredCustomerBookBindingConfiguration | PhotoConfiguration
export type ManualCost = { locked: boolean; total: number; items: { id: string; description: string; quantity: number; amount: number }[] }
export type ManualPaymentReview =
  | { state: 'confirmed'; submissionId: string; orderId: string; paymentId: string }
  | { state: 'awaiting_payment'; submissionId: string; amount: string; fingerprint: string; gcash: { merchantName: string; assetUrl: string } | null }
export type ManualFileState = { id: string; name: string; validationStatus: 'pending' | 'valid' | 'invalid'; message: string | null; analysisStatus: string | null; totalPages: number | null }
export type ManualDocumentPage = { file_id:string; page_number:number; is_blank:boolean }
export type ManualLockedConfiguration =
  | { serviceCode:'bw_print'; paperSize:string; paperStock:null; quantity:number; finishingItems:{code:string;quantity:number;targetFileId:string|null;targetPageNumber:number|null}[] }
  | { serviceCode:'colored_print'; paperSize:string; paperStock:string|null; quantity:number; finishingItems:{code:string;quantity:number;targetFileId:string|null;targetPageNumber:number|null}[] }
  | { serviceCode:'book_binding'; paperSize:string; quantity:number; titleLines:number; names:number }
  | { serviceCode:'photo_print'; mode:'package'|'loose_print'; optionCode:string; optionName:string; quantity:number; material:'matte'|'glossy'; addOns:string[]; nameToDisplay:string|null }
export type ManualLockedReview = { submissionId:string; branchId:string; lockedAt:string; fingerprint:string; amount:string; configuration:ManualLockedConfiguration }
export type ManualActionResult<T> = { ok: true; value: T } | { ok: false; message: string }
export const manualUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
export function manualRecord(value: unknown): value is Record<string, unknown> { return !!value && typeof value === 'object' && !Array.isArray(value) }
const exact = (value: Record<string, unknown>, keys: string[]) => Object.keys(value).sort().join(',') === keys.sort().join(',')
const positiveInteger=(value:unknown):value is number=>Number.isSafeInteger(value)&&Number(value)>0
const nonnegativeInteger=(value:unknown):value is number=>Number.isSafeInteger(value)&&Number(value)>=0
const nonempty=(value:unknown):value is string=>typeof value==='string'&&value.trim().length>0
const moneyText=(value:unknown):value is string=>typeof value==='string'&&/^\d+\.\d{2}$/.test(value)&&Number(value)>0&&Number.isSafeInteger(Math.round(Number(value)*100))
export function parseManualLockedReview(value:unknown,submissionId:string,branchId:string,serviceCode:string,fingerprint:string,amount:string):ManualLockedReview|null {
  if(!manualRecord(value)||!exact(value,['contract_version','submission_id','branch_id','service_code','status','configuration_locked_at','quote_fingerprint','locked_total_amount','configuration'])
    ||value.contract_version!==1||value.submission_id!==submissionId||value.branch_id!==branchId||value.service_code!==serviceCode
    ||value.status!=='payment_pending'||!manualUuid.test(submissionId)||!manualUuid.test(branchId)
    ||typeof value.configuration_locked_at!=='string'||!Number.isFinite(Date.parse(value.configuration_locked_at))
    ||value.quote_fingerprint!==fingerprint||typeof fingerprint!=='string'||!/^[0-9a-f]{64}$/.test(fingerprint)
    ||value.locked_total_amount!==amount||!moneyText(amount)||!manualRecord(value.configuration))return null
  const c=value.configuration
  let configuration:ManualLockedConfiguration
  if(serviceCode==='bw_print'||serviceCode==='colored_print'){
    if(!exact(c,['paper_size','paper_stock','quantity','finishing_items'])||!['short','a4','long',...(serviceCode==='colored_print'?['a5']:[])].includes(String(c.paper_size))
      ||!positiveInteger(c.quantity)||!Array.isArray(c.finishing_items)||c.finishing_items.length>100
      ||(serviceCode==='bw_print'&&c.paper_stock!==null)
      ||(serviceCode==='colored_print'&&!((c.paper_stock===null&&['short','a4','long'].includes(String(c.paper_size)))
        ||(['c2s_glossy_120','c2s_glossy_150','c2s_matte_150'].includes(String(c.paper_stock))&&['a4','a5'].includes(String(c.paper_size))))))return null
    const finishingItems=[] as {code:string;quantity:number;targetFileId:string|null;targetPageNumber:number|null}[]
    for(const item of c.finishing_items){
      if(!manualRecord(item)||!exact(item,['code','quantity','target_file_id','target_page_number'])
        ||!['staple','folder','lamination','folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'].includes(String(item.code))
        ||!positiveInteger(item.quantity)||!(item.target_file_id===null||typeof item.target_file_id==='string'&&manualUuid.test(item.target_file_id))
        ||!(item.target_page_number===null||positiveInteger(item.target_page_number))
        ||(item.code==='lamination'&&(item.target_file_id===null||item.target_page_number===null)))return null
      finishingItems.push({code:item.code as string,quantity:item.quantity as number,targetFileId:item.target_file_id as string|null,targetPageNumber:item.target_page_number as number|null})
    }
    configuration=serviceCode==='bw_print'
      ?{serviceCode,paperSize:c.paper_size as string,paperStock:null,quantity:c.quantity as number,finishingItems}
      :{serviceCode,paperSize:c.paper_size as string,paperStock:c.paper_stock as string|null,quantity:c.quantity as number,finishingItems}
  }else if(serviceCode==='book_binding'){
    if(!exact(c,['paper_size','quantity','book_title_line_count','book_name_count'])||!['short','a4','long'].includes(String(c.paper_size))
      ||!positiveInteger(c.quantity)||!nonnegativeInteger(c.book_title_line_count)||!nonnegativeInteger(c.book_name_count))return null
    configuration={serviceCode,paperSize:c.paper_size as string,quantity:c.quantity as number,titleLines:c.book_title_line_count as number,names:c.book_name_count as number}
  }else if(serviceCode==='photo_print'){
    if(!exact(c,['mode','option_code','option_name','quantity','material','selected_add_ons','name_to_display'])
      ||(c.mode!=='package'&&c.mode!=='loose_print')||!nonempty(c.option_code)||!nonempty(c.option_name)
      ||!positiveInteger(c.quantity)||(c.material!=='matte'&&c.material!=='glossy')
      ||(c.mode==='package'&&c.material!=='matte')||!Array.isArray(c.selected_add_ons)
      ||c.selected_add_ons.length>3||c.selected_add_ons.some(a=>!['with_name','formal_attire','toga'].includes(String(a)))
      ||new Set(c.selected_add_ons).size!==c.selected_add_ons.length
      ||(c.mode==='loose_print'&&c.selected_add_ons.length>0)
      ||(c.selected_add_ons.includes('formal_attire')&&c.selected_add_ons.includes('toga'))
      ||!(c.name_to_display===null||nonempty(c.name_to_display))
      ||(c.selected_add_ons.includes('with_name')&&!nonempty(c.name_to_display)))return null
    configuration={serviceCode,mode:c.mode,optionCode:c.option_code,optionName:c.option_name,quantity:c.quantity as number,material:c.material,addOns:c.selected_add_ons as string[],nameToDisplay:c.name_to_display as string|null}
  }else return null
  return {submissionId,branchId,lockedAt:value.configuration_locked_at,fingerprint,amount,configuration}
}
export function parseManualPaymentReview(value: unknown, submissionId: string): ManualPaymentReview | null {
  if (!manualRecord(value) || value.submission_id !== submissionId || !manualUuid.test(submissionId)) return null
  if (value.state === 'confirmed') {
    if (!exact(value, ['state','submission_id','order_id','payment_id']) || typeof value.order_id !== 'string' || !manualUuid.test(value.order_id) || typeof value.payment_id !== 'string' || !manualUuid.test(value.payment_id)) return null
    return { state: 'confirmed', submissionId, orderId: value.order_id, paymentId: value.payment_id }
  }
  if (value.state !== 'awaiting_payment' || !exact(value,['state','submission_id','amount','quote_fingerprint','gcash']) || typeof value.amount !== 'string' || !/^\d+\.\d{2}$/.test(value.amount) || !Number.isFinite(Number(value.amount)) || !Number.isSafeInteger(Math.round(Number(value.amount)*100)) || Number(value.amount) <= 0 || typeof value.quote_fingerprint !== 'string' || !/^[0-9a-f]{64}$/.test(value.quote_fingerprint)) return null
  let gcash: Extract<ManualPaymentReview,{state:'awaiting_payment'}>['gcash'] = null
  if (value.gcash !== null) {
    if (!manualRecord(value.gcash) || !exact(value.gcash,['merchant_name','asset_url']) || typeof value.gcash.merchant_name !== 'string' || !value.gcash.merchant_name.trim() || typeof value.gcash.asset_url !== 'string') return null
    try { const url = new URL(value.gcash.asset_url); if (url.protocol !== 'https:' || url.username || url.password || url.hash || url.search) return null } catch { return null }
    gcash = { merchantName:value.gcash.merchant_name, assetUrl:value.gcash.asset_url }
  }
  return { state:'awaiting_payment', submissionId, amount:value.amount, fingerprint:value.quote_fingerprint, gcash }
}
export function parseManualFiles(value: unknown, submissionId: string): ManualFileState[] | null {
  if (!manualRecord(value) || !exact(value,['submission_id','files']) || value.submission_id !== submissionId || !Array.isArray(value.files) || value.files.length > 100) return null
  const result: ManualFileState[] = []
  for (const f of value.files) {
    if (!manualRecord(f) || !exact(f,['id','name','validation_status','validation_message','analysis_status','total_pages']) || typeof f.id !== 'string' || !manualUuid.test(f.id) || typeof f.name !== 'string' || !['pending','valid','invalid'].includes(String(f.validation_status)) || (f.validation_message !== null && typeof f.validation_message !== 'string') || (f.analysis_status !== null && !['queued','processing','completed','failed'].includes(String(f.analysis_status))) || (f.total_pages !== null && (!Number.isSafeInteger(f.total_pages) || Number(f.total_pages)<1))) return null
    if (result.some(row=>row.id===f.id)) return null
    result.push({id:f.id,name:f.name,validationStatus:f.validation_status as ManualFileState['validationStatus'],message:f.validation_message as string|null,analysisStatus:f.analysis_status as string|null,totalPages:f.total_pages as number|null})
  }
  return result
}
