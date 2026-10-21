import { readCancelledOrdersReport, type CancelledOrdersReport } from '../reporting/cancelled-orders'
import { parseReceiptReconciliation, validateOperatingReport, validateOperatingPartition, type ReceiptReconciliation } from '../payments/reporting-classification'
import 'server-only'

import { requireBranchAdmin } from '../auth/branch-admin'

export const reportPeriodModes = ['day', 'week', 'month', 'custom'] as const
export type ReportPeriodMode = typeof reportPeriodModes[number]

type SearchValue = string | string[] | undefined
type JsonRecord = Record<string, unknown>

export type ReportPeriod = {
  mode: ReportPeriodMode
  startDate: string
  endDate: string
  customRangeInvalid: boolean
}

export type ReportService = {
  serviceCode: string
  serviceDisplayName: string
  ordersReceived: number
  percentageOfOrders: number
  completedOrders: number
  successfulPayments: number
  collectedRevenue: number
  averageOrderValue: number
  outputQuantity: number | null
  outputUnit: string
}

export type ReportInventoryItem = {
  itemCode: string
  itemDisplayName: string
  category: string
  baseUnit: string
  reportingUnit: string | null
  unitsPerReportingUnit: number
  quantityOnHand: number
  minimumThreshold: number
  stockStatus: 'out_of_stock' | 'low_stock' | 'in_stock'
}

export type ReportInventoryMovement = {
  itemCode: string
  itemDisplayName: string
  category: string
  baseUnit: string
  reportingUnit: string | null
  unitsPerReportingUnit: number
  manualRestock: number
  manualAdjustment: number
  systemAdjustment: number
  transferDispatch: number
  transferReceipt: number
  transferReturn: number
  automaticConsumption: number
  consumptionInReportingUnit: number | null
  netMovement: number
  transactionCount: number
}

export type BranchAdminReport = {
  cancelledOrders?: CancelledOrdersReport | null
  financialReconciliation: ReceiptReconciliation | null
  report: { branchName: string; branchAddress: string; startDate: string; endDate: string; generatedAt: string; currency: 'PHP' }
  kpis: {
    ordersReceived: number; confirmedOrders: number; completedOrders: number
    collectedRevenue: number; successfulPaymentCount: number; averageOrderValue: number
    registeredOrders: number; walkInOrders: number; uniqueRegisteredCustomers: number
    walkInCustomerVisits: number; totalCustomersServed: number; releasedOrders: number
    activeOrders: number; currentQueueCount: number; lowStockItems: number
  }
  orderOperations: {
    currentStatusCounts: { pending: number; confirmed: number; processing: number; readyForClaiming: number; completed: number }
    peakOrderingHour: number | null
  }
  customerActivity: { uniqueRegisteredCustomers: number; walkInCustomerVisits: number; totalCustomersServed: number }
  revenuePayments: {
    collectedRevenue: number; successfulPaymentCount: number; averageOrderValue: number
    byPaymentMethod: { cash: number; gcashCounter: number; gcashOnline: number }
    byOrderType: { registered: number; walkIn: number }
  }
  dailySales: Array<{ date: string; ordersReceived: number; successfulPayments: number; collectedRevenue: number }>
  servicePerformance: ReportService[]
  resourceUtilization: ReportInventoryMovement[]
  inventoryStatus: ReportInventoryItem[]
  queuePerformance: {
    queueEntries: number; currentQueueCount: number; averageQueueWaitSeconds: number | null
    longestQueueWaitSeconds: number | null; averageJobDurationSeconds: number | null
    averageConfirmationToReadySeconds: number | null
  }
  tarpaulinProduction: { ordersReceived: number; completedOrders: number; piecesReceived: number; squareFeetReceived: number }
}

const isoDatePattern = /^\d{4}-\d{2}-\d{2}$/

function first(value: SearchValue) { return Array.isArray(value) ? value[0] : value }
function record(value: unknown): value is JsonRecord { return typeof value === 'object' && value !== null && !Array.isArray(value) }
function exactKeys(value: JsonRecord, keys: readonly string[]) {
  const actual = Object.keys(value)
  return actual.length === keys.length && actual.every((key) => keys.includes(key))
}
function string(value: unknown): value is string { return typeof value === 'string' }
function nullableString(value: unknown): value is string | null { return value === null || string(value) }
function number(value: unknown): number | null {
  const parsed = typeof value === 'number' ? value : typeof value === 'string' ? Number(value) : Number.NaN
  return Number.isFinite(parsed) ? parsed : null
}
function nonnegative(value: unknown) { const parsed = number(value); return parsed !== null && parsed >= 0 ? parsed : null }
function integer(value: unknown) { const parsed = number(value); return parsed !== null && Number.isSafeInteger(parsed) && parsed >= 0 ? parsed : null }
function nullableNonnegative(value: unknown) { return value === null ? null : nonnegative(value) }
function isDate(value: unknown): value is string {
  if (!string(value) || !isoDatePattern.test(value)) return false
  const [year, month, day] = value.split('-').map(Number)
  const date = new Date(Date.UTC(year, month - 1, day))
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day
}

function manilaToday() {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Manila', year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(new Date())
  const value = Object.fromEntries(parts.map((part) => [part.type, part.value]))
  return `${value.year}-${value.month}-${value.day}`
}

function shiftDate(value: string, days: number) {
  const [year, month, day] = value.split('-').map(Number)
  const date = new Date(Date.UTC(year, month - 1, day + days))
  return date.toISOString().slice(0, 10)
}

function defaultPeriod(mode: Exclude<ReportPeriodMode, 'custom'>, today: string): ReportPeriod {
  if (mode === 'day') return { mode, startDate: today, endDate: today, customRangeInvalid: false }
  if (mode === 'month') return { mode, startDate: `${today.slice(0, 8)}01`, endDate: today, customRangeInvalid: false }
  const day = new Date(`${today}T00:00:00Z`).getUTCDay()
  return { mode, startDate: shiftDate(today, -(day === 0 ? 6 : day - 1)), endDate: today, customRangeInvalid: false }
}

export function normalizeReportPeriod(input: { period?: SearchValue; from?: SearchValue; to?: SearchValue }): ReportPeriod {
  const today = manilaToday()
  const requestedMode = first(input.period)
  const mode = reportPeriodModes.includes(requestedMode as ReportPeriodMode) ? requestedMode as ReportPeriodMode : 'month'
  if (mode !== 'custom') return defaultPeriod(mode, today)
  const from = first(input.from)
  const to = first(input.to)
  if (isDate(from) && isDate(to) && from <= to) {
    return { mode, startDate: from, endDate: to, customRangeInvalid: false }
  }
  return { ...defaultPeriod('month', today), customRangeInvalid: true }
}

export function parsePrintableReportPeriod(input: { period?: SearchValue; from?: SearchValue; to?: SearchValue }): ReportPeriod | null {
  const mode = input.period
  if (typeof mode !== 'string' || !reportPeriodModes.includes(mode as ReportPeriodMode)) return null
  if (mode === 'custom') {
    if (!isDate(input.from) || !isDate(input.to) || input.from > input.to) return null
  } else if (input.from !== undefined || input.to !== undefined) return null
  return normalizeReportPeriod(input)
}
function parseInventoryItem(value: unknown): ReportInventoryItem | null {
  if (!record(value) || !exactKeys(value, ['item_code','item_display_name','category','base_unit','reporting_unit','units_per_reporting_unit','quantity_on_hand','minimum_threshold','stock_status'])
      || !string(value.item_code) || !string(value.item_display_name) || !string(value.category)
      || !string(value.base_unit) || !nullableString(value.reporting_unit)
      || !['out_of_stock', 'low_stock', 'in_stock'].includes(String(value.stock_status))) return null
  const units = nonnegative(value.units_per_reporting_unit)
  const quantity = nonnegative(value.quantity_on_hand)
  const threshold = nonnegative(value.minimum_threshold)
  if (units === null || units === 0 || quantity === null || threshold === null) return null
  return { itemCode: value.item_code, itemDisplayName: value.item_display_name, category: value.category,
    baseUnit: value.base_unit, reportingUnit: value.reporting_unit, unitsPerReportingUnit: units,
    quantityOnHand: quantity, minimumThreshold: threshold,
    stockStatus: value.stock_status as ReportInventoryItem['stockStatus'] }
}

function parseMovement(value: unknown): ReportInventoryMovement | null {
  const keys = ['item_code','item_display_name','category','base_unit','reporting_unit','units_per_reporting_unit','manual_restock','manual_adjustment','system_adjustment','transfer_dispatch','transfer_receipt','transfer_return','automatic_consumption','consumption_in_reporting_unit','net_movement','transaction_count']
  const transferKeys = ['transfer_dispatch','transfer_receipt','transfer_return']
  if (!record(value) || !(exactKeys(value, keys) || exactKeys(value, keys.filter(key => !transferKeys.includes(key)))
      || exactKeys(value, keys.filter(key => key !== 'system_adjustment' && !transferKeys.includes(key))))
      || !string(value.item_code) || !string(value.item_display_name) || !string(value.category)
      || !string(value.base_unit) || !nullableString(value.reporting_unit)) return null
  const units = nonnegative(value.units_per_reporting_unit); const restock = nonnegative(value.manual_restock)
  const adjustment = number(value.manual_adjustment); const system = Object.hasOwn(value, 'system_adjustment') ? number(value.system_adjustment) : 0; const consumption = nonnegative(value.automatic_consumption)
  const dispatch = Object.hasOwn(value, 'transfer_dispatch') ? nonnegative(value.transfer_dispatch) : 0
  const receipt = Object.hasOwn(value, 'transfer_receipt') ? nonnegative(value.transfer_receipt) : 0
  const returned = Object.hasOwn(value, 'transfer_return') ? nonnegative(value.transfer_return) : 0
  const reportingConsumption = nullableNonnegative(value.consumption_in_reporting_unit)
  const net = number(value.net_movement); const count = integer(value.transaction_count)
  if ([units, restock, adjustment, system, dispatch, receipt, returned, consumption, net, count].some((item) => item === null) || units === 0 || reportingConsumption === null && value.consumption_in_reporting_unit !== null) return null
  return { itemCode: value.item_code, itemDisplayName: value.item_display_name, category: value.category,
    baseUnit: value.base_unit, reportingUnit: value.reporting_unit, unitsPerReportingUnit: units!,
    manualRestock: restock!, manualAdjustment: adjustment!, systemAdjustment: system!, transferDispatch: dispatch!, transferReceipt: receipt!, transferReturn: returned!, automaticConsumption: consumption!,
    consumptionInReportingUnit: reportingConsumption, netMovement: net!, transactionCount: count! }
}

function parseLegacyReport(value: unknown): BranchAdminReport | null {
  if (!record(value) || !exactKeys(value, ['report','kpis','order_operations','customer_activity','revenue_payments','daily_sales','service_performance','resource_utilization','inventory_status','queue_performance','tarpaulin_production'])
      || !record(value.report) || !record(value.kpis) || !record(value.order_operations)
      || !record(value.customer_activity) || !record(value.revenue_payments)
      || !Array.isArray(value.daily_sales) || !Array.isArray(value.service_performance)
      || !Array.isArray(value.resource_utilization) || !Array.isArray(value.inventory_status)
      || !record(value.queue_performance) || !record(value.tarpaulin_production)) return null
  const meta = value.report; const k = value.kpis; const operations = value.order_operations
  const customers = value.customer_activity; const revenue = value.revenue_payments
  const queue = value.queue_performance; const tarpaulin = value.tarpaulin_production
  if (!exactKeys(meta, ['branch_name','branch_address','start_date','end_date','generated_at','currency'])
      || !exactKeys(k, ['orders_received','confirmed_orders','completed_orders','collected_revenue','successful_payment_count','average_order_value','registered_orders','walk_in_orders','unique_registered_customers','walk_in_customer_visits','total_customers_served','released_orders','active_orders','current_queue_count','low_stock_items'])
      || !exactKeys(operations, ['current_status_counts','peak_ordering_hour'])
      || !exactKeys(customers, ['unique_registered_customers','walk_in_customer_visits','total_customers_served'])
      || !exactKeys(revenue, ['collected_revenue','successful_payment_count','average_order_value','by_payment_method','by_order_type'])
      || !exactKeys(queue, ['queue_entries','current_queue_count','average_queue_wait_seconds','longest_queue_wait_seconds','average_job_duration_seconds','average_confirmation_to_ready_seconds'])
      || !exactKeys(tarpaulin, ['orders_received','completed_orders','pieces_received','square_feet_received'])
      || !string(meta.branch_name) || !string(meta.branch_address) || !isDate(meta.start_date) || !isDate(meta.end_date)
      || !string(meta.generated_at) || !Number.isFinite(Date.parse(meta.generated_at))
      || meta.currency !== 'PHP' || !record(operations.current_status_counts)
      || !record(revenue.by_payment_method) || !record(revenue.by_order_type)) return null
  const statusCounts = operations.current_status_counts
  if (!exactKeys(statusCounts, ['pending','confirmed','processing','ready_for_claiming','completed'])
      || !exactKeys(revenue.by_payment_method, ['cash','gcash_counter','gcash_online'])
      || !exactKeys(revenue.by_order_type, ['registered','walk_in'])) return null

  const requiredKpis = ['orders_received','confirmed_orders','completed_orders','successful_payment_count','registered_orders','walk_in_orders','unique_registered_customers','walk_in_customer_visits','total_customers_served','released_orders','active_orders','current_queue_count','low_stock_items'] as const
  if (requiredKpis.some((key) => integer(k[key]) === null)) return null
  const collectedRevenue = nonnegative(k.collected_revenue); const averageOrderValue = nonnegative(k.average_order_value)
  if (collectedRevenue === null || averageOrderValue === null) return null
  const statusKeys = ['pending','confirmed','processing','ready_for_claiming','completed'] as const
  if (statusKeys.some((key) => integer(statusCounts[key]) === null)) return null
  const peak = operations.peak_ordering_hour
  if (peak !== null && (!Number.isSafeInteger(peak) || (peak as number) < 0 || (peak as number) > 23)) return null

  const dailySales = value.daily_sales.map((row) => {
    if (!record(row) || !exactKeys(row, ['date','orders_received','successful_payments','collected_revenue']) || !isDate(row.date)) return null
    const orders = integer(row.orders_received); const payments = integer(row.successful_payments); const amount = nonnegative(row.collected_revenue)
    return orders === null || payments === null || amount === null ? null : { date: row.date, ordersReceived: orders, successfulPayments: payments, collectedRevenue: amount }
  })
  const services = value.service_performance.map((row): ReportService | null => {
    if (!record(row) || !exactKeys(row, ['service_code','service_display_name','orders_received','percentage_of_orders','completed_orders','successful_payments','collected_revenue','average_order_value','output_quantity','output_unit'])
        || !string(row.service_code) || !string(row.service_display_name) || !string(row.output_unit)) return null
    const orders = integer(row.orders_received); const percentage = nonnegative(row.percentage_of_orders)
    const completed = integer(row.completed_orders); const payments = integer(row.successful_payments)
    const amount = nonnegative(row.collected_revenue); const average = nonnegative(row.average_order_value)
    const output = nullableNonnegative(row.output_quantity)
    return [orders, percentage, completed, payments, amount, average].some((item) => item === null)
      || (output === null && row.output_quantity !== null) ? null : {
      serviceCode: row.service_code, serviceDisplayName: row.service_display_name, ordersReceived: orders!, percentageOfOrders: percentage!,
      completedOrders: completed!, successfulPayments: payments!, collectedRevenue: amount!, averageOrderValue: average!, outputQuantity: output, outputUnit: row.output_unit,
    }
  })
  const inventory = value.inventory_status.map(parseInventoryItem)
  const movements = value.resource_utilization.map(parseMovement)
  const serviceCodes = services.map((service) => service?.serviceCode).sort()
  if ([...dailySales, ...services, ...inventory, ...movements].some((item) => item === null)
      || serviceCodes.join(',') !== 'book_binding,bw_print,colored_print,photo_print,tarpaulin_printing') return null

  const method = revenue.by_payment_method; const orderType = revenue.by_order_type
  const cash = nonnegative(method.cash); const counter = nonnegative(method.gcash_counter); const online = nonnegative(method.gcash_online)
  const registeredRevenue = nonnegative(orderType.registered); const walkInRevenue = nonnegative(orderType.walk_in)
  const revenueTotal = nonnegative(revenue.collected_revenue); const revenueCount = integer(revenue.successful_payment_count); const revenueAverage = nonnegative(revenue.average_order_value)
  const queueEntries = integer(queue.queue_entries); const currentQueue = integer(queue.current_queue_count)
  const queueWait = nullableNonnegative(queue.average_queue_wait_seconds); const longestWait = nullableNonnegative(queue.longest_queue_wait_seconds)
  const jobDuration = nullableNonnegative(queue.average_job_duration_seconds); const turnaround = nullableNonnegative(queue.average_confirmation_to_ready_seconds)
  const tarpaulinOrders = integer(tarpaulin.orders_received); const tarpaulinCompleted = integer(tarpaulin.completed_orders)
  const tarpaulinPieces = integer(tarpaulin.pieces_received); const squareFeet = nonnegative(tarpaulin.square_feet_received)
  const customerUnique = integer(customers.unique_registered_customers); const customerVisits = integer(customers.walk_in_customer_visits); const customerTotal = integer(customers.total_customers_served)
  if ([cash,counter,online,registeredRevenue,walkInRevenue,revenueTotal,revenueCount,revenueAverage,queueEntries,currentQueue,
    tarpaulinOrders,tarpaulinCompleted,tarpaulinPieces,squareFeet,customerUnique,customerVisits,customerTotal].some((item) => item === null)
    || (queueWait === null && queue.average_queue_wait_seconds !== null)
    || (longestWait === null && queue.longest_queue_wait_seconds !== null)
    || (jobDuration === null && queue.average_job_duration_seconds !== null)
    || (turnaround === null && queue.average_confirmation_to_ready_seconds !== null)) return null

  return {
    financialReconciliation: null,
    report: { branchName: meta.branch_name, branchAddress: meta.branch_address, startDate: meta.start_date, endDate: meta.end_date, generatedAt: meta.generated_at, currency: 'PHP' },
    kpis: { ordersReceived: integer(k.orders_received)!, confirmedOrders: integer(k.confirmed_orders)!, completedOrders: integer(k.completed_orders)!,
      collectedRevenue, successfulPaymentCount: integer(k.successful_payment_count)!, averageOrderValue,
      registeredOrders: integer(k.registered_orders)!, walkInOrders: integer(k.walk_in_orders)!, uniqueRegisteredCustomers: integer(k.unique_registered_customers)!,
      walkInCustomerVisits: integer(k.walk_in_customer_visits)!, totalCustomersServed: integer(k.total_customers_served)!, releasedOrders: integer(k.released_orders)!,
      activeOrders: integer(k.active_orders)!, currentQueueCount: integer(k.current_queue_count)!, lowStockItems: integer(k.low_stock_items)! },
    orderOperations: { currentStatusCounts: { pending: integer(statusCounts.pending)!, confirmed: integer(statusCounts.confirmed)!,
      processing: integer(statusCounts.processing)!, readyForClaiming: integer(statusCounts.ready_for_claiming)!, completed: integer(statusCounts.completed)! }, peakOrderingHour: peak as number | null },
    customerActivity: { uniqueRegisteredCustomers: customerUnique!, walkInCustomerVisits: customerVisits!, totalCustomersServed: customerTotal! },
    revenuePayments: { collectedRevenue: revenueTotal!, successfulPaymentCount: revenueCount!, averageOrderValue: revenueAverage!,
      byPaymentMethod: { cash: cash!, gcashCounter: counter!, gcashOnline: online! }, byOrderType: { registered: registeredRevenue!, walkIn: walkInRevenue! } },
    dailySales: dailySales as BranchAdminReport['dailySales'], servicePerformance: services as ReportService[],
    resourceUtilization: movements as ReportInventoryMovement[], inventoryStatus: inventory as ReportInventoryItem[],
    queuePerformance: { queueEntries: queueEntries!, currentQueueCount: currentQueue!, averageQueueWaitSeconds: queueWait,
      longestQueueWaitSeconds: longestWait, averageJobDurationSeconds: jobDuration, averageConfirmationToReadySeconds: turnaround },
    tarpaulinProduction: { ordersReceived: tarpaulinOrders!, completedOrders: tarpaulinCompleted!, piecesReceived: tarpaulinPieces!, squareFeetReceived: squareFeet! },
  }
}

export function parseBranchAdminReport(value: unknown): BranchAdminReport | null {
  if (!record(value)) return null
  if (!Object.hasOwn(value, 'reporting_contract_version')) return parseLegacyReport(value)
  if (value.reporting_contract_version !== 2 || !Object.hasOwn(value, 'financial_reconciliation')) return null
  try {
    const { reporting_contract_version: version, financial_reconciliation: financial, ...legacy } = value
    if (version !== 2) return null
    const report = parseLegacyReport(legacy)
    if (!report) return null
    const classified = parseReceiptReconciliation(financial)
    validateOperatingReport(classified, report.kpis.collectedRevenue, report.kpis.successfulPaymentCount)
    validateOperatingReport(classified, report.revenuePayments.collectedRevenue, report.revenuePayments.successfulPaymentCount)
    validateOperatingReport(classified, report.dailySales.reduce((sum, row) => sum + row.collectedRevenue, 0), report.dailySales.reduce((sum, row) => sum + row.successfulPayments, 0))
    validateOperatingReport(classified, report.servicePerformance.reduce((sum, row) => sum + row.collectedRevenue, 0), report.servicePerformance.reduce((sum, row) => sum + row.successfulPayments, 0))
    for (const row of report.dailySales) validateOperatingPartition(classified, partition => partition.activity_date === row.date, row.collectedRevenue, row.successfulPayments)
    for (const row of report.servicePerformance) validateOperatingPartition(classified, partition => partition.service_code === row.serviceCode, row.collectedRevenue, row.successfulPayments)
    for (const [method, amount] of [['cash',report.revenuePayments.byPaymentMethod.cash],['gcash_counter',report.revenuePayments.byPaymentMethod.gcashCounter],['gcash_online',report.revenuePayments.byPaymentMethod.gcashOnline]] as const) validateOperatingPartition(classified, partition => partition.method === method, amount)
    validateOperatingPartition(classified, row => row.order_type === 'registered', report.revenuePayments.byOrderType.registered)
    validateOperatingPartition(classified, row => row.order_type === 'walk_in', report.revenuePayments.byOrderType.walkIn)
    if (new Set(classified.partitions.map(row => row.branch_id)).size > 1 || classified.partitions.some(row => row.activity_date < report.report.startDate || row.activity_date > report.report.endDate)) return null
    return { ...report, financialReconciliation: classified }
  } catch { return null }
}

export async function getBranchAdminReport(period: ReportPeriod): Promise<BranchAdminReport> {
  const { supabase, branchId } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_admin_reports', {
    p_start_date: period.startDate,
    p_end_date: period.endDate,
  })
  const report = error ? null : parseBranchAdminReport(data)
  if (!report) throw new Error('SwiftPress could not load a valid Branch Performance & Operations Report.')
  if (report.report.startDate !== period.startDate || report.report.endDate !== period.endDate) throw new Error('Invalid protected reporting period.')
  const cancelledOrders = report.financialReconciliation ? await readCancelledOrdersReport(supabase, branchId, period.startDate, period.endDate) : null
  return { ...report, cancelledOrders }
}
