import { readCancelledOrdersReport, type CancelledOrdersReport } from '../reporting/cancelled-orders'
import { parseReceiptReconciliation, validateOperatingReport, validateOperatingPartition, type ReceiptReconciliation } from '../payments/reporting-classification'
import 'server-only'

import { requireSuperAdmin } from '../auth/super-admin'

type SearchValue = string | string[] | undefined
type Spec = 'text' | 'uuid' | 'date' | 'timestamp' | 'count' | 'amount' | 'signed' | 'positive' | 'boolean' | 'hour' | 'nullableText' | 'nullableUuid' | 'nullableAmount' | 'nullableTimestamp' | 'nullableHour' | readonly string[] | { [key: string]: Spec } | [Spec]

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const datePattern = /^\d{4}-\d{2}-\d{2}$/
const serviceCodes = ['bw_print', 'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing'] as const

export function isISODate(value: unknown): value is string {
  if (typeof value !== 'string' || !datePattern.test(value)) return false
  const [year, month, day] = value.split('-').map(Number)
  const date = new Date(Date.UTC(year, month - 1, day))
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day
}

function scalar(value: SearchValue): string | undefined {
  if (Array.isArray(value)) throw new Error('Repeated report parameters are not allowed.')
  return value
}

export function normalizeBranch(value: SearchValue): string | null {
  const branch = scalar(value)
  if (!branch) return null
  if (!uuidPattern.test(branch)) throw new Error('Select a valid reporting branch.')
  return branch.toLowerCase()
}

function manilaToday(): string {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Manila', year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(new Date())
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]))
  return `${values.year}-${values.month}-${values.day}`
}

function shift(value: string, days: number): string {
  const [year, month, day] = value.split('-').map(Number)
  return new Date(Date.UTC(year, month - 1, day + days)).toISOString().slice(0, 10)
}

export type ReportPeriod = { mode: 'day' | 'week' | 'month' | 'custom'; startDate: string; endDate: string }

export function normalizeReportPeriod(input: { period?: SearchValue; from?: SearchValue; to?: SearchValue }): ReportPeriod {
  const mode = scalar(input.period) || 'month'
  const today = manilaToday()
  if (mode === 'day') return { mode, startDate: today, endDate: today }
  if (mode === 'week') {
    const weekday = new Date(`${today}T00:00:00Z`).getUTCDay()
    return { mode, startDate: shift(today, -(weekday === 0 ? 6 : weekday - 1)), endDate: today }
  }
  if (mode === 'month') return { mode, startDate: `${today.slice(0, 8)}01`, endDate: today }
  if (mode !== 'custom') throw new Error('Select a valid reporting period.')
  const from = scalar(input.from); const to = scalar(input.to)
  if (!isISODate(from) || !isISODate(to) || from > to) throw new Error('Enter a valid inclusive custom date range.')
  return { mode, startDate: from, endDate: to }
}

export function parsePrintableReportPeriod(input: { period?: SearchValue; from?: SearchValue; to?: SearchValue }): ReportPeriod | null {
  const mode = input.period
  if (typeof mode !== 'string' || !['day', 'week', 'month', 'custom'].includes(mode)) return null
  if (mode === 'custom') {
    if (!isISODate(input.from) || !isISODate(input.to) || input.from > input.to) return null
  } else if (input.from !== undefined || input.to !== undefined) return null
  return normalizeReportPeriod(input)
}
function parse(spec: Spec, value: unknown): unknown {
  if (Array.isArray(spec)) {
    if (spec.length === 1 && typeof spec[0] !== 'string') {
      if (!Array.isArray(value)) throw new Error('Malformed report array.')
      return value.map((row) => parse(spec[0], row))
    }
    if (typeof value !== 'string' || !(spec as readonly string[]).includes(value)) throw new Error('Malformed report enum.')
    return value
  }
  if (typeof spec === 'object') {
    const fields = spec as { [key: string]: Spec }
    if (typeof value !== 'object' || value === null || Array.isArray(value)) throw new Error('Malformed report object.')
    const row = value as Record<string, unknown>
    const expected = Object.keys(fields)
    if (Object.keys(row).length !== expected.length || Object.keys(row).some((key) => !expected.includes(key))) throw new Error('Unexpected report fields.')
    return Object.fromEntries(expected.map((key) => [key, parse(fields[key], row[key])]))
  }
  if (spec.startsWith('nullable') && value === null) return null
  if (spec === 'boolean') { if (typeof value !== 'boolean') throw new Error('Malformed report boolean.'); return value }
  if (spec === 'text' || spec === 'nullableText') { if (typeof value !== 'string') throw new Error('Malformed report text.'); return value }
  if (spec === 'uuid' || spec === 'nullableUuid') { if (typeof value !== 'string' || !uuidPattern.test(value)) throw new Error('Malformed report UUID.'); return value }
  if (spec === 'date') { if (!isISODate(value)) throw new Error('Malformed report date.'); return value }
  if (spec === 'timestamp' || spec === 'nullableTimestamp') { if (typeof value !== 'string' || !Number.isFinite(Date.parse(value))) throw new Error('Malformed report timestamp.'); return value }
  if (typeof value !== 'number' || !Number.isFinite(value)) throw new Error('Malformed report number.')
  if (spec === 'count' && (!Number.isSafeInteger(value) || value < 0)) throw new Error('Malformed report count.')
  if ((spec === 'amount' || spec === 'nullableAmount') && value < 0) throw new Error('Malformed report amount.')
  if (spec === 'positive' && value <= 0) throw new Error('Malformed report unit conversion.')
  if ((spec === 'hour' || spec === 'nullableHour') && (!Number.isInteger(value) || value < 0 || value > 23)) throw new Error('Malformed report hour.')
  return value
}

const branchSpec = { id: 'uuid', name: 'text', address: 'text', is_active: 'boolean' } satisfies Record<string, Spec>
const branchMetricSpec = {
  branch_id: 'uuid', branch_name: 'text', branch_is_active: 'boolean', orders_received: 'count', confirmed_orders: 'count',
  completed_orders: 'count', registered_orders: 'count', walk_in_orders: 'count', successful_payments: 'count',
  collected_revenue: 'amount', average_order_value: 'amount', released_orders: 'count', inventory_transaction_count: 'count',
  active_orders: 'count', current_standard_queue_count: 'count', low_stock_items: 'count', out_of_stock_items: 'count',
} satisfies Record<string, Spec>
const queueMetricSpec = { queue_entries: 'count', current_standard_queue_count: 'count', average_queue_wait_seconds: 'nullableAmount',
  longest_queue_wait_seconds: 'nullableAmount', average_job_duration_seconds: 'nullableAmount',
  average_confirmation_to_ready_seconds: 'nullableAmount' } satisfies Record<string, Spec>
const tarpaulinMetricSpec = { orders_received: 'count', completed_orders: 'count', pieces_received: 'count', square_feet_received: 'amount' } satisfies Record<string, Spec>
const itemSpec = { branch_id: 'uuid', branch_name: 'text', item_code: 'text', item_display_name: 'text', category: 'text',
  base_unit: 'text', reporting_unit: 'nullableText', units_per_reporting_unit: 'positive' } satisfies Record<string, Spec>

const reportSpec: Spec = {
  report: { scope: ['all_branches', 'branch'], selected_branch_id: 'nullableUuid', selected_branch_name: 'nullableText',
    start_date: 'date', end_date: 'date', generated_at: 'timestamp', currency: ['PHP'] },
  branches: [branchSpec],
  kpis: { branch_count: 'count', active_branch_count: 'count', orders_received: 'count', confirmed_orders: 'count',
    completed_orders: 'count', collected_revenue: 'amount', successful_payment_count: 'count', average_order_value: 'amount',
    registered_orders: 'count', walk_in_orders: 'count', unique_registered_customers: 'count', walk_in_customer_visits: 'count',
    total_customers_served: 'count', released_orders: 'count', active_orders: 'count', current_standard_queue_count: 'count',
    low_stock_items: 'count', out_of_stock_items: 'count' },
  order_operations: { current_status_counts: { pending: 'count', confirmed: 'count', processing: 'count', ready_for_claiming: 'count', completed: 'count' }, peak_ordering_hour: 'nullableHour' },
  customer_activity: { unique_registered_customers: 'count', walk_in_customer_visits: 'count', total_customers_served: 'count',
    registered_customers: [{ branch_id: 'uuid', branch_name: 'text', customer_id: 'uuid', customer_display_name: 'text',
      orders_received: 'count', successful_payments: 'count', collected_revenue: 'amount', last_activity_at: 'timestamp' }] },
  revenue_payments: { collected_revenue: 'amount', successful_payment_count: 'count', average_order_value: 'amount',
    by_payment_method: { cash: 'amount', gcash_counter: 'amount', gcash_online: 'amount' },
    by_order_type: { registered: 'amount', walk_in: 'amount' } },
  daily_sales: [{ date: 'date', orders_received: 'count', successful_payments: 'count', collected_revenue: 'amount' }],
  service_performance: [{ service_code: serviceCodes, service_display_name: 'text', orders_received: 'count',
    percentage_of_orders: 'amount', completed_orders: 'count', successful_payments: 'count', collected_revenue: 'amount',
    average_order_value: 'amount', output_quantity: 'nullableAmount', output_unit: 'text' }],
  branch_performance: [branchMetricSpec],
  resource_utilization: [{ ...itemSpec, manual_restock: 'amount', manual_adjustment: 'signed', system_adjustment: 'signed', transfer_dispatch: 'amount', transfer_receipt: 'amount', transfer_return: 'amount', automatic_consumption: 'amount',
    consumption_in_reporting_unit: 'nullableAmount', net_movement: 'signed', transaction_count: 'count' }],
  inventory_status: [{ ...itemSpec, quantity_on_hand: 'amount', minimum_threshold: 'amount', stock_status: ['out_of_stock', 'low_stock', 'in_stock'] }],
  queue_performance: { ...queueMetricSpec, branches: [{ branch_id: 'uuid', branch_name: 'text', ...queueMetricSpec }] },
  tarpaulin_production: { ...tarpaulinMetricSpec, branches: [{ branch_id: 'uuid', branch_name: 'text', ...tarpaulinMetricSpec }] },
}

export type SuperAdminReport = {
  cancelledOrders?: CancelledOrdersReport | null
  financialReconciliation: ReceiptReconciliation | null
  report: { scope: 'all_branches' | 'branch'; selected_branch_id: string | null; selected_branch_name: string | null; start_date: string; end_date: string; generated_at: string; currency: 'PHP' }
  branches: Array<{ id: string; name: string; address: string; is_active: boolean }>
  kpis: { branch_count: number; active_branch_count: number; orders_received: number; confirmed_orders: number; completed_orders: number; collected_revenue: number; successful_payment_count: number; average_order_value: number; registered_orders: number; walk_in_orders: number; unique_registered_customers: number; walk_in_customer_visits: number; total_customers_served: number; released_orders: number; active_orders: number; current_standard_queue_count: number; low_stock_items: number; out_of_stock_items: number }
  order_operations: { current_status_counts: { pending: number; confirmed: number; processing: number; ready_for_claiming: number; completed: number }; peak_ordering_hour: number | null }
  customer_activity: { unique_registered_customers: number; walk_in_customer_visits: number; total_customers_served: number; registered_customers: Array<{ branch_id: string; branch_name: string; customer_id: string; customer_display_name: string; orders_received: number; successful_payments: number; collected_revenue: number; last_activity_at: string }> }
  revenue_payments: { collected_revenue: number; successful_payment_count: number; average_order_value: number; by_payment_method: { cash: number; gcash_counter: number; gcash_online: number }; by_order_type: { registered: number; walk_in: number } }
  daily_sales: Array<{ date: string; orders_received: number; successful_payments: number; collected_revenue: number }>
  service_performance: Array<{ service_code: string; service_display_name: string; orders_received: number; percentage_of_orders: number; completed_orders: number; successful_payments: number; collected_revenue: number; average_order_value: number; output_quantity: number | null; output_unit: string }>
  branch_performance: Array<{ branch_id: string; branch_name: string; branch_is_active: boolean; orders_received: number; confirmed_orders: number; completed_orders: number; registered_orders: number; walk_in_orders: number; successful_payments: number; collected_revenue: number; average_order_value: number; released_orders: number; inventory_transaction_count: number; active_orders: number; current_standard_queue_count: number; low_stock_items: number; out_of_stock_items: number }>
  resource_utilization: Array<{ branch_id: string; branch_name: string; item_code: string; item_display_name: string; category: string; base_unit: string; reporting_unit: string | null; units_per_reporting_unit: number; manual_restock: number; manual_adjustment: number; system_adjustment: number; transfer_dispatch: number; transfer_receipt: number; transfer_return: number; automatic_consumption: number; consumption_in_reporting_unit: number | null; net_movement: number; transaction_count: number }>
  inventory_status: Array<{ branch_id: string; branch_name: string; item_code: string; item_display_name: string; category: string; base_unit: string; reporting_unit: string | null; units_per_reporting_unit: number; quantity_on_hand: number; minimum_threshold: number; stock_status: 'out_of_stock' | 'low_stock' | 'in_stock' }>
  queue_performance: { queue_entries: number; current_standard_queue_count: number; average_queue_wait_seconds: number | null; longest_queue_wait_seconds: number | null; average_job_duration_seconds: number | null; average_confirmation_to_ready_seconds: number | null; branches: Array<{ branch_id: string; branch_name: string; queue_entries: number; current_standard_queue_count: number; average_queue_wait_seconds: number | null; longest_queue_wait_seconds: number | null; average_job_duration_seconds: number | null; average_confirmation_to_ready_seconds: number | null }> }
  tarpaulin_production: { orders_received: number; completed_orders: number; pieces_received: number; square_feet_received: number; branches: Array<{ branch_id: string; branch_name: string; orders_received: number; completed_orders: number; pieces_received: number; square_feet_received: number }> }
}

function normalizeLegacyReport(value: unknown): unknown {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return value
  const report = value as Record<string, unknown>
  if (!Array.isArray(report.resource_utilization)) return value
  const newKeys = Object.keys(((reportSpec as Record<string, Spec>).resource_utilization as [Record<string, Spec>])[0])
  return { ...report, resource_utilization: report.resource_utilization.map(row => {
    if (!row || typeof row !== 'object' || Array.isArray(row)) return row
    const transferKeys = ['transfer_dispatch','transfer_receipt','transfer_return']
    const legacyKeys = newKeys.filter(key => !transferKeys.includes(key))
    const originalKeys = legacyKeys.filter(key => key !== 'system_adjustment')
    const keys = Object.keys(row)
    const exact = (expected: string[]) => keys.length === expected.length && expected.every(key => Object.hasOwn(row, key))
    if (!exact(originalKeys) && !exact(legacyKeys) && !exact(newKeys)) return row
    return { ...row, system_adjustment: Object.hasOwn(row, 'system_adjustment') ? row.system_adjustment : 0,
      transfer_dispatch: Object.hasOwn(row, 'transfer_dispatch') ? row.transfer_dispatch : 0,
      transfer_receipt: Object.hasOwn(row, 'transfer_receipt') ? row.transfer_receipt : 0,
      transfer_return: Object.hasOwn(row, 'transfer_return') ? row.transfer_return : 0 }
  }) }
}

export function parseSuperAdminReport(value: unknown): SuperAdminReport {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Malformed report.')
  const input = value as Record<string, unknown>
  if (!Object.hasOwn(input, 'reporting_contract_version')) return { ...(parse(reportSpec, normalizeLegacyReport(value)) as Omit<SuperAdminReport, 'financialReconciliation'>), financialReconciliation: null }
  if (input.reporting_contract_version !== 2 || !Object.hasOwn(input, 'financial_reconciliation')) throw new Error('Unsupported reporting contract.')
  const { reporting_contract_version: version, financial_reconciliation: financial, ...legacy } = input
  if (version !== 2) throw new Error('Unsupported reporting contract.')
  const report = parse(reportSpec, normalizeLegacyReport(legacy)) as Omit<SuperAdminReport, 'financialReconciliation'>
  const classified = parseReceiptReconciliation(financial)
  validateOperatingReport(classified, report.kpis.collected_revenue, report.kpis.successful_payment_count)
  validateOperatingReport(classified, report.revenue_payments.collected_revenue, report.revenue_payments.successful_payment_count)
  validateOperatingReport(classified, report.daily_sales.reduce((sum, row) => sum + row.collected_revenue, 0), report.daily_sales.reduce((sum, row) => sum + row.successful_payments, 0))
  validateOperatingReport(classified, report.branch_performance.reduce((sum, row) => sum + row.collected_revenue, 0), report.branch_performance.reduce((sum, row) => sum + row.successful_payments, 0))
  validateOperatingReport(classified, report.service_performance.reduce((sum, row) => sum + row.collected_revenue, 0), report.service_performance.reduce((sum, row) => sum + row.successful_payments, 0))
  for (const row of report.daily_sales) validateOperatingPartition(classified, partition => partition.activity_date === row.date, row.collected_revenue, row.successful_payments)
  for (const row of report.service_performance) validateOperatingPartition(classified, partition => partition.service_code === row.service_code, row.collected_revenue, row.successful_payments)
  for (const row of report.branch_performance) validateOperatingPartition(classified, partition => partition.branch_id === row.branch_id, row.collected_revenue, row.successful_payments)
  for (const row of report.customer_activity.registered_customers) validateOperatingPartition(classified, partition => partition.branch_id === row.branch_id && partition.customer_id === row.customer_id, row.collected_revenue, row.successful_payments)
  for (const [method, amount] of Object.entries(report.revenue_payments.by_payment_method)) validateOperatingPartition(classified, partition => partition.method === method, amount)
  for (const [type, amount] of Object.entries(report.revenue_payments.by_order_type)) validateOperatingPartition(classified, partition => partition.order_type === type, amount)
  if (classified.partitions.some(row => !report.branches.some(branch => branch.id === row.branch_id) || row.activity_date < report.report.start_date || row.activity_date > report.report.end_date)) throw new Error('Receipt scope is invalid.')
  return { ...report, financialReconciliation: classified }
}

export async function getSuperAdminReport(branch: string | null, period: ReportPeriod): Promise<SuperAdminReport> {
  const { supabase } = await requireSuperAdmin()
  const { data, error } = await supabase.rpc('get_super_admin_reports', {
    p_branch_id: branch, p_start_date: period.startDate, p_end_date: period.endDate,
  })
  if (error) throw new Error('SwiftPress could not load the protected Super Admin report.')
  const result = parseSuperAdminReport(data)
  if (result.report.start_date !== period.startDate || result.report.end_date !== period.endDate ||
      result.report.selected_branch_id !== branch || result.service_performance.length !== 5 ||
      new Set(result.service_performance.map((row) => row.service_code)).size !== 5 ||
      serviceCodes.some((code) => !result.service_performance.some((row) => row.service_code === code)) ||
      (branch === null ? result.report.scope !== 'all_branches' : result.report.scope !== 'branch')) {
    throw new Error('Protected report scope or service set is invalid.')
  }
  const branchIds = new Set(result.branches.map((row) => row.id))
  const scoped = (id: string) => branchIds.has(id) && (branch === null || id === branch)
  if (branchIds.size !== result.branches.length ||
      (branch !== null && !branchIds.has(branch)) ||
      (branch === null ? result.branch_performance.length !== branchIds.size : result.branch_performance.length !== 1) ||
      result.branch_performance.some((row) => !scoped(row.branch_id)) ||
      result.customer_activity.registered_customers.some((row) => !scoped(row.branch_id)) ||
      result.resource_utilization.some((row) => !scoped(row.branch_id)) ||
      result.inventory_status.some((row) => !scoped(row.branch_id) ||
        row.stock_status !== (row.quantity_on_hand === 0 ? 'out_of_stock' : row.quantity_on_hand <= row.minimum_threshold ? 'low_stock' : 'in_stock')) ||
      result.queue_performance.branches.some((row) => !scoped(row.branch_id)) ||
      result.tarpaulin_production.branches.some((row) => !scoped(row.branch_id)) ||
      result.daily_sales.some((row) => row.date < period.startDate || row.date > period.endDate)) {
    throw new Error('Protected report branch or inventory data is invalid.')
  }
  const cancelledOrders = result.financialReconciliation ? await readCancelledOrdersReport(supabase, branch, period.startDate, period.endDate) : null
  if (cancelledOrders?.items.some(row => !branchIds.has(row.branch_id))) throw new Error('Invalid cancellation history branch.')
  return { ...result, cancelledOrders }
}
