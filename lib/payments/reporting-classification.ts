export type ReceiptTotals = {
  operating_collections: number; cancelled_order_receipts: number; other_verified_receipts: number; gross_verified_receipts: number
  operating_payment_count: number; cancelled_payment_count: number; other_payment_count: number; gross_payment_count: number
  integrity_exception_count: number; open_order_exceptional: number; submission_only_exceptional: number; integrity_exception: number
}
export type ReceiptPartition = ReceiptTotals & {
  branch_id: string; activity_date: string; method: 'cash' | 'gcash_counter' | 'gcash_online'
  service_code: string | null; order_type: 'registered' | 'walk_in' | null; customer_id: string | null
}
export type ReceiptReconciliation = {
  totals: ReceiptTotals; partitions: ReceiptPartition[]; cancellations_in_period: number; currently_cancelled_orders: number
}
const amountKeys = ['operating_collections','cancelled_order_receipts','other_verified_receipts','gross_verified_receipts',
  'open_order_exceptional','submission_only_exceptional','integrity_exception'] as const
const countKeys = ['operating_payment_count','cancelled_payment_count','other_payment_count','gross_payment_count','integrity_exception_count'] as const
const totalKeys = [...amountKeys, ...countKeys]
const dimensionKeys = ['branch_id','activity_date','method','service_code','order_type','customer_id']
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const services = ['bw_print','colored_print','book_binding','photo_print','tarpaulin_printing']
function object(value: unknown): value is Record<string, unknown> { return !!value && typeof value === 'object' && !Array.isArray(value) }
function keys(value: Record<string, unknown>, expected: readonly string[]) {
  return Object.keys(value).length === expected.length && expected.every(key => Object.hasOwn(value, key))
}
function count(value: unknown): value is number { return typeof value === 'number' && Number.isSafeInteger(value) && value >= 0 }
// Compare persisted PHP values in centavos; never round an unrepresentable value into acceptance.
export function receiptCentavos(value: unknown): number {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0) throw new Error('Malformed receipt amount.')
  const cents = Math.round(value * 100)
  if (!Number.isSafeInteger(cents) || Math.abs(value * 100 - cents) > 0.000001) throw new Error('Malformed receipt precision.')
  return cents
}
function totals(value: Record<string, unknown>): ReceiptTotals {
  for (const key of amountKeys) receiptCentavos(value[key])
  if (countKeys.some(key => !count(value[key]))) throw new Error('Malformed receipt count.')
  const t = value as unknown as ReceiptTotals
  if (receiptCentavos(t.operating_collections) + receiptCentavos(t.cancelled_order_receipts) + receiptCentavos(t.other_verified_receipts) !== receiptCentavos(t.gross_verified_receipts)
    || t.operating_payment_count + t.cancelled_payment_count + t.other_payment_count !== t.gross_payment_count
    || receiptCentavos(t.open_order_exceptional) + receiptCentavos(t.submission_only_exceptional) + receiptCentavos(t.integrity_exception) !== receiptCentavos(t.other_verified_receipts)
    || t.integrity_exception_count > t.other_payment_count) throw new Error('Receipt categories do not reconcile.')
  for (const [amount, payments] of [[t.operating_collections,t.operating_payment_count], [t.cancelled_order_receipts,t.cancelled_payment_count],
    [t.other_verified_receipts,t.other_payment_count], [t.gross_verified_receipts,t.gross_payment_count], [t.integrity_exception,t.integrity_exception_count]]) {
    if ((amount === 0) !== (payments === 0)) throw new Error('Receipt amount and count disagree.')
  }
  return t
}
export function parseReceiptReconciliation(value: unknown): ReceiptReconciliation {
  if (!object(value) || !keys(value, ['totals','partitions','cancellations_in_period','currently_cancelled_orders'])
    || !object(value.totals) || !keys(value.totals, totalKeys) || !Array.isArray(value.partitions)
    || !count(value.cancellations_in_period) || !count(value.currently_cancelled_orders)
    || value.cancellations_in_period > value.currently_cancelled_orders) throw new Error('Malformed receipt reconciliation.')
  const total = totals(value.totals)
  const seen = new Set<string>()
  const partitions = value.partitions.map(row => {
    if (!object(row) || !keys(row, [...totalKeys, ...dimensionKeys]) || typeof row.branch_id !== 'string' || !uuid.test(row.branch_id)
      || typeof row.activity_date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(row.activity_date)
      || new Date(row.activity_date + 'T00:00:00Z').toISOString().slice(0, 10) !== row.activity_date
      || !['cash','gcash_counter','gcash_online'].includes(String(row.method))
      || !(row.service_code === null || services.includes(String(row.service_code)))
      || !(row.order_type === null || ['registered','walk_in'].includes(String(row.order_type)))
      || !(row.customer_id === null || typeof row.customer_id === 'string' && uuid.test(row.customer_id))) throw new Error('Malformed receipt partition.')
    totals(row)
    const identity = JSON.stringify(dimensionKeys.map(key => row[key]))
    if (seen.has(identity)) throw new Error('Duplicate receipt partition.')
    seen.add(identity)
    return row as unknown as ReceiptPartition
  })
  for (const key of totalKeys) {
    const amount = (amountKeys as readonly string[]).includes(key)
    const sum = partitions.reduce((sum, row) => sum + (amount ? receiptCentavos(row[key]) : row[key]), 0)
    if (!Number.isSafeInteger(sum) || sum !== (amount ? receiptCentavos(total[key]) : total[key])) throw new Error('Receipt partitions do not reconcile.')
  }
  return { totals: total, partitions, cancellations_in_period: value.cancellations_in_period, currently_cancelled_orders: value.currently_cancelled_orders }
}
export function collectionLabel(value: ReceiptReconciliation | null) {
  void value
  return 'Collected Revenue'
}
export function validateOperatingReport(value: ReceiptReconciliation, amount: number, payments: number) {
  if (receiptCentavos(value.totals.operating_collections) !== receiptCentavos(amount) || value.totals.operating_payment_count !== payments) {
    throw new Error('Operating report does not match verified receipt classification.')
  }
}
export function validateOperatingPartition(value: ReceiptReconciliation, match: (row: ReceiptPartition) => boolean, amount: number, payments?: number) {
  const rows = value.partitions.filter(match)
  if (rows.reduce((sum, row) => sum + receiptCentavos(row.operating_collections), 0) !== receiptCentavos(amount)
    || payments !== undefined && rows.reduce((sum, row) => sum + row.operating_payment_count, 0) !== payments) {
    throw new Error('Operating dimension does not match receipt classification.')
  }
}

export function reportFinancialValue(value: ReceiptReconciliation | null, amount: number, formatter?: Intl.NumberFormat): string | number {
  return value ? formatter ? formatter.format(amount) : amount : 'Temporarily unavailable'
}
