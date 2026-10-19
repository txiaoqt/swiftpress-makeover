export type FinancialState = {
 contract_version: 1 | 2; submission_id: string; order_id: string | null; order_status: string | null;
 closed_at: string | null; closure_approval_reference: string | null; closure_reason?: string | null;
 bulk_eligible: boolean; arrangement: 'full' | 'installments'; total_centavos: number;
 deposit_centavos: number; deposit_paid_centavos: number; paid_centavos: number; remaining_centavos: number;
 excess_centavos: number; settled: boolean; balance_due: boolean; collection_blocked: boolean;
 arrangement_locked: boolean; unsafe_attempts: boolean;
 attempts: Array<{id:string;checkout_session_id:string|null;status:'pending'|'successful'|'failed'|'expired';resolved:boolean}>;
 receipts: Array<{ id: string; kind: 'full'|'deposit'|'balance'; method: 'gcash_online'|'cash'|'gcash_counter';
  amount_centavos: number; paid_at: string; collector_id: string|null; provider_payment_id: string|null;
  event_id: string|null; exceptional: boolean }>;
}
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const record = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)
const nullableText = (v: unknown) => v === null || typeof v === 'string'
const date = (v: unknown) => typeof v === 'string' && Number.isFinite(Date.parse(v))
export function parseFinancialState(value: unknown): FinancialState | null {
 if (!record(value) || (value.contract_version !== 1 && value.contract_version !== 2) || typeof value.submission_id !== 'string' || !uuid.test(value.submission_id)
  || !(value.order_id === null || typeof value.order_id === 'string' && uuid.test(value.order_id))
  || !(value.order_status === null || ['pending','confirmed','processing','ready_for_claiming','completed'].includes(String(value.order_status))) || !(value.closed_at === null || date(value.closed_at))
  || !nullableText(value.closure_approval_reference) || !['full','installments'].includes(String(value.arrangement))) return null
 for (const key of ['total_centavos','deposit_centavos','deposit_paid_centavos','paid_centavos','remaining_centavos','excess_centavos']) {
  if (!Number.isSafeInteger(value[key]) || Number(value[key]) < 0) return null
 }
 for (const key of ['bulk_eligible','settled','balance_due','collection_blocked','arrangement_locked','unsafe_attempts']) {
  if (typeof value[key] !== 'boolean') return null
 }
 const reason = value.contract_version === 2 ? value.closure_reason : null
 const evidence = (v: unknown) => typeof v === 'string' && Array.from(v.trim()).length >= 1 && Array.from(v.trim()).length <= 500
 if (value.contract_version === 2 && !nullableText(reason)) return null
 if ((value.order_id === null) !== (value.order_status === null)
  || value.closed_at === null && (value.closure_approval_reference !== null || reason !== null)
  || value.closed_at !== null && (value.order_id === null || value.order_status === 'completed'
    || !(evidence(value.closure_approval_reference) || evidence(reason))
    || value.closure_approval_reference !== null && reason !== null)
  || value.closure_approval_reference !== null && !evidence(value.closure_approval_reference)
  || reason !== null && !evidence(reason)) return null
 const total = Number(value.total_centavos), paid = Number(value.paid_centavos)
 if (value.balance_due !== (value.arrangement === 'installments' && value.order_status === 'ready_for_claiming' && value.closed_at === null && paid < total)
  || total <= 0 || paid > total || Number(value.remaining_centavos) !== total-paid || value.settled !== (paid === total)
  || (value.arrangement === 'installments' && (value.bulk_eligible !== true || total < 2
   || value.deposit_centavos !== Math.ceil(total/2)))
  || (value.arrangement === 'full' && (value.deposit_centavos !== 0 || value.deposit_paid_centavos !== 0))) return null
 if (!Array.isArray(value.attempts) || !value.attempts.every(a=>record(a) && typeof a.id==='string' && uuid.test(a.id)
  && nullableText(a.checkout_session_id) && ['pending','successful','failed','expired'].includes(String(a.status)) && typeof a.resolved==='boolean')) return null
 if (!Array.isArray(value.receipts) || !value.receipts.every(r => record(r) && typeof r.id === 'string' && uuid.test(r.id)
  && ['full','deposit','balance'].includes(String(r.kind)) && ['gcash_online','cash','gcash_counter'].includes(String(r.method))
  && Number.isSafeInteger(r.amount_centavos) && Number(r.amount_centavos)>0 && date(r.paid_at)
  && nullableText(r.collector_id) && nullableText(r.provider_payment_id) && nullableText(r.event_id) && typeof r.exceptional === 'boolean')) return null
 const attempts=value.attempts as FinancialState['attempts']
 if (new Set(attempts.map(a=>a.id)).size!==attempts.length || value.unsafe_attempts!==attempts.some(a=>!a.resolved)
  || value.collection_blocked!==(value.closed_at!==null || Number(value.excess_centavos)>0 || paid>=total)) return null
 const receipts = value.receipts as FinancialState['receipts']
 const legitimate=receipts.filter(r=>!r.exceptional)
 if (value.arrangement_locked!==(receipts.length>0)) return null
 if (value.arrangement==='full' && (legitimate.length>1 || legitimate.some(r=>r.kind!=='full'||r.amount_centavos!==total))) return null
 if (value.arrangement==='installments' && (legitimate.some(r=>r.kind==='full'
   || r.amount_centavos!==(r.kind==='deposit'?Math.ceil(total/2):Math.floor(total/2)))
   || legitimate.filter(r=>r.kind==='deposit').length>1 || legitimate.filter(r=>r.kind==='balance').length>1
   || legitimate.some(r=>r.kind==='balance') && !legitimate.some(r=>r.kind==='deposit'))) return null
 if (new Set(receipts.map(r=>r.id)).size !== receipts.length
  || receipts.filter(r=>!r.exceptional).reduce((s,r)=>s+r.amount_centavos,0) !== paid
  || receipts.filter(r=>r.exceptional).reduce((s,r)=>s+r.amount_centavos,0) !== value.excess_centavos
  || receipts.filter(r=>!r.exceptional && r.kind==='deposit').reduce((s,r)=>s+r.amount_centavos,0) !== value.deposit_paid_centavos) return null
 return value as FinancialState
}
export function isMissingFinancialContract(error: {code?:string} | null) {
 return error?.code === 'PGRST202' || error?.code === '42883'
}
export function bulkEligible(type: string, service: string, quantity: number) {
 return type === 'registered' && Number.isSafeInteger(quantity) && (
  (service === 'bw_print' || service === 'colored_print') && quantity >= 200
  || service === 'book_binding' && quantity >= 10 || service === 'tarpaulin_printing' && quantity >= 10)
}
