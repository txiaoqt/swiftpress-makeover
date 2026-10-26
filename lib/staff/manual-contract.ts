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
export type ManualActionResult<T> = { ok: true; value: T } | { ok: false; message: string }
export const manualUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
export function manualRecord(value: unknown): value is Record<string, unknown> { return !!value && typeof value === 'object' && !Array.isArray(value) }
const exact = (value: Record<string, unknown>, keys: string[]) => Object.keys(value).sort().join(',') === keys.sort().join(',')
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
