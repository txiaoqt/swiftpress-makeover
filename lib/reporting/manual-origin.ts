import { parseReceiptReconciliation, receiptCentavos, type ReceiptReconciliation } from '../payments/reporting-classification'

export type ManualOriginReceipt = {
  origin: 'customer_initiated' | 'staff_initiated' | 'unresolved'
  order_type: 'registered' | 'walk_in' | null
  method: 'cash' | 'gcash_counter' | 'gcash_online'
  category: 'operating' | 'cancelled' | 'other'
  receipt_count: number
  amount: number
}
export type ManualOriginReport = {
  version: 3; financial_contract_version: 2; branch_id: string | null
  start_date: string; end_date: string; origin_receipts: ManualOriginReceipt[]
  financial_reconciliation: ReceiptReconciliation
}
const object = (v: unknown): v is Record<string, unknown> => !!v && typeof v === 'object' && !Array.isArray(v)
const exact = (v: Record<string, unknown>, keys: string[]) => Object.keys(v).length === keys.length && keys.every(k => Object.hasOwn(v, k))

/** Additive origin audit only; the canonical MR08 V2 reader remains the financial authority. */
export function parseManualOriginReport(value: unknown, branch: string | null, start: string, end: string): ManualOriginReport {
  if (!object(value) || !exact(value, ['version','financial_contract_version','branch_id','start_date','end_date','origin_receipts','financial_reconciliation'])
    || value.version !== 3 || value.financial_contract_version !== 2 || value.branch_id !== branch
    || value.start_date !== start || value.end_date !== end || !Array.isArray(value.origin_receipts)) throw new Error('Malformed origin report scope.')
  const financial = parseReceiptReconciliation(value.financial_reconciliation)
  if (financial.partitions.some(p => (branch !== null && p.branch_id !== branch) || p.activity_date < start || p.activity_date > end)) throw new Error('Origin report financial scope mismatch.')
  const seen = new Set<string>()
  const rows = value.origin_receipts.map(row => {
    if (!object(row) || !exact(row, ['origin','order_type','method','category','receipt_count','amount'])
      || !['customer_initiated','staff_initiated','unresolved'].includes(String(row.origin))
      || !(row.order_type === null || ['registered','walk_in'].includes(String(row.order_type)))
      || !['cash','gcash_counter','gcash_online'].includes(String(row.method))
      || !['operating','cancelled','other'].includes(String(row.category))
      || typeof row.receipt_count !== 'number' || !Number.isSafeInteger(row.receipt_count) || row.receipt_count < 1
      || (row.origin === 'staff_initiated' && (row.order_type !== 'walk_in' || row.method === 'gcash_online'))
      || receiptCentavos(row.amount) < 1) throw new Error('Malformed origin receipt.')
    const key = JSON.stringify([row.origin,row.order_type,row.method,row.category])
    if (seen.has(key)) throw new Error('Duplicate origin receipt dimension.')
    seen.add(key)
    return row as unknown as ManualOriginReceipt
  })
  for (const method of ['cash','gcash_counter','gcash_online'] as const) {
    for (const [category, amount, count] of [
      ['operating','operating_collections','operating_payment_count'],
      ['cancelled','cancelled_order_receipts','cancelled_payment_count'],
      ['other','other_verified_receipts','other_payment_count'],
    ] as const) {
      for (const type of ['registered','walk_in',null] as const) {
        const origins = rows.filter(r => r.method === method && r.category === category && r.order_type === type)
        const partitions = financial.partitions.filter(r => r.method === method && r.order_type === type)
        if (origins.reduce((n,r) => n + receiptCentavos(r.amount),0) !== partitions.reduce((n,r) => n + receiptCentavos(r[amount]),0)
          || origins.reduce((n,r) => n + r.receipt_count,0) !== partitions.reduce((n,r) => n + r[count],0)) throw new Error('Origin receipts do not reconcile with MR08.')
      }
    }
  }
  return { version:3, financial_contract_version:2, branch_id:branch, start_date:start, end_date:end, origin_receipts:rows, financial_reconciliation:financial }
}
