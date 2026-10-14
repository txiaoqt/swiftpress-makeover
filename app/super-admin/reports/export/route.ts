import { collectionLabel, receiptCentavos, type ReceiptPartition } from '../../../../lib/payments/reporting-classification'
import { requireSuperAdmin } from '../../../../lib/auth/super-admin'
import { getSuperAdminReport, isISODate, normalizeBranch, type SuperAdminReport } from '../../../../lib/super-admin/reporting-and-export'

type Cell = string | number | null
type Dataset = 'receipt-reconciliation' | 'daily-sales' | 'service-performance' | 'branch-performance' | 'inventory-status' | 'inventory-movement' | 'queue-performance' | 'tarpaulin-production' | 'customer-activity'
const datasets: Dataset[] = ['receipt-reconciliation', 'daily-sales', 'service-performance', 'branch-performance', 'inventory-status', 'inventory-movement', 'queue-performance', 'tarpaulin-production', 'customer-activity']

function cell(value: Cell): string {
  if (value === null) return ''
  if (typeof value === 'number') return String(value)
  const safe = /^[=+\-@]/.test(value.trimStart()) ? `'${value}` : value
  return `"${safe.replaceAll('"', '""')}"`
}

function csv(headers: string[], rows: Cell[][]): string {
  return '\uFEFF' + [headers, ...rows].map((row) => row.map(cell).join(',')).join('\r\n') + '\r\n'
}

function operatingDataFor(dataset: Dataset, report: SuperAdminReport): { headers: string[]; rows: Cell[][] } {
  switch (dataset) {
    case 'receipt-reconciliation': throw new Error('Use the reconciled export.');
    case 'daily-sales': return { headers: ['Date', 'Orders Received', report.financialReconciliation ? 'Operating Payment Count' : 'Legacy Successful Receipt Count', collectionLabel(report.financialReconciliation) + ' (PHP)'],
      rows: report.daily_sales.map((r) => [r.date, r.orders_received, r.successful_payments, r.collected_revenue]) }
    case 'service-performance': return { headers: ['Service Code', 'Service Name', 'Orders Received', 'Share (%)', 'Completed Orders', report.financialReconciliation ? 'Operating Payment Count' : 'Legacy Successful Receipt Count', collectionLabel(report.financialReconciliation) + ' (PHP)', 'Average Order Value (PHP)', 'Output Quantity', 'Output Unit'],
      rows: report.service_performance.map((r) => [r.service_code, r.service_display_name, r.orders_received, r.percentage_of_orders, r.completed_orders, r.successful_payments, r.collected_revenue, r.average_order_value, r.output_quantity, r.output_unit]) }
    case 'branch-performance': return { headers: ['Branch ID', 'Branch Name', 'Branch Status', 'Orders Received', 'Confirmed Orders', 'Completed Orders', 'Registered Orders', 'Walk-In Orders', report.financialReconciliation ? 'Operating Payment Count' : 'Legacy Successful Receipt Count', collectionLabel(report.financialReconciliation) + ' (PHP)', 'Average Order Value (PHP)', 'Released Orders', 'Inventory Transactions', 'Current Active Orders', 'Current Standard Queue', 'Current Low Stock Items', 'Current Out of Stock Items'],
      rows: report.branch_performance.map((r) => [r.branch_id, r.branch_name, r.branch_is_active ? 'Active' : 'Inactive', r.orders_received, r.confirmed_orders, r.completed_orders, r.registered_orders, r.walk_in_orders, r.successful_payments, r.collected_revenue, r.average_order_value, r.released_orders, r.inventory_transaction_count, r.active_orders, r.current_standard_queue_count, r.low_stock_items, r.out_of_stock_items]) }
    case 'inventory-status': return { headers: ['Branch ID', 'Branch Name', 'Item Code', 'Item Name', 'Category', 'Base Unit', 'Reporting Unit', 'Units per Reporting Unit', 'Current Quantity on Hand', 'Current Minimum Threshold', 'Current Stock Status'],
      rows: report.inventory_status.map((r) => [r.branch_id, r.branch_name, r.item_code, r.item_display_name, r.category, r.base_unit, r.reporting_unit, r.units_per_reporting_unit, r.quantity_on_hand, r.minimum_threshold, r.stock_status]) }
    case 'inventory-movement': return { headers: ['Branch ID', 'Branch Name', 'Item Code', 'Item Name', 'Category', 'Base Unit', 'Reporting Unit', 'Units per Reporting Unit', 'Manual Restock', 'Manual Adjustment', 'System Adjustment', 'Automatic Consumption', 'Consumption in Reporting Unit', 'Net Movement', 'Transaction Count'],
      rows: report.resource_utilization.map((r) => [r.branch_id, r.branch_name, r.item_code, r.item_display_name, r.category, r.base_unit, r.reporting_unit, r.units_per_reporting_unit, r.manual_restock, r.manual_adjustment, r.system_adjustment, r.automatic_consumption, r.consumption_in_reporting_unit, r.net_movement, r.transaction_count]) }
    case 'queue-performance': return { headers: ['Scope', 'Branch ID', 'Branch Name', 'Standard Queue Entries', 'Current Standard Queue', 'Average Queue Wait (seconds)', 'Longest Queue Wait (seconds)', 'Average Job Duration (seconds)', 'Average Confirmation to Ready (seconds)'],
      rows: [['Overall', null, report.report.selected_branch_name ?? 'All branches', report.queue_performance.queue_entries, report.queue_performance.current_standard_queue_count, report.queue_performance.average_queue_wait_seconds, report.queue_performance.longest_queue_wait_seconds, report.queue_performance.average_job_duration_seconds, report.queue_performance.average_confirmation_to_ready_seconds],
        ...report.queue_performance.branches.map((r): Cell[] => ['Branch', r.branch_id, r.branch_name, r.queue_entries, r.current_standard_queue_count, r.average_queue_wait_seconds, r.longest_queue_wait_seconds, r.average_job_duration_seconds, r.average_confirmation_to_ready_seconds])] }
    case 'tarpaulin-production': return { headers: ['Scope', 'Branch ID', 'Branch Name', 'Orders Received', 'Completed Orders', 'Pieces Received', 'Square Feet Received'],
      rows: [['Overall', null, report.report.selected_branch_name ?? 'All branches', report.tarpaulin_production.orders_received, report.tarpaulin_production.completed_orders, report.tarpaulin_production.pieces_received, report.tarpaulin_production.square_feet_received],
        ...report.tarpaulin_production.branches.map((r): Cell[] => ['Branch', r.branch_id, r.branch_name, r.orders_received, r.completed_orders, r.pieces_received, r.square_feet_received])] }
    case 'customer-activity': return { headers: ['Branch ID', 'Branch Name', 'Customer ID', 'Customer Name', 'Orders Received', report.financialReconciliation ? 'Operating Payment Count' : 'Legacy Successful Receipt Count', collectionLabel(report.financialReconciliation) + ' (PHP)', 'Last Activity'],
      rows: report.customer_activity.registered_customers.map((r) => [r.branch_id, r.branch_name, r.customer_id, r.customer_display_name, r.orders_received, r.successful_payments, r.collected_revenue, r.last_activity_at]) }
  }
}

function dataFor(dataset: Dataset, report: SuperAdminReport): { headers: string[]; rows: Cell[][] } {
  const classified = report.financialReconciliation
  if (dataset === 'receipt-reconciliation') {
    if (!classified) throw new Error('Receipt reconciliation is temporarily unavailable until the reporting update is applied.')
    return {
      headers: ['Branch ID','Branch Name','Payment Date (Asia/Manila)','Payment Method','Service','Order Type','Customer ID',
        'Operating Collections (PHP)','Cancelled-Order Receipts (PHP)','Other Verified Receipts Requiring Reconciliation (PHP)','Gross Verified Receipts (PHP)',
        'Operating Receipt Count','Cancelled Receipt Count','Other Receipt Count','Gross Receipt Count','Open-Order Exceptional (PHP)','Submission-Only Exceptional (PHP)','Integrity Exceptions (PHP)','Integrity Exception Count'],
      rows: classified.partitions.map(row => [row.branch_id, report.branches.find(branch => branch.id === row.branch_id)?.name ?? 'Unallocated', row.activity_date, row.method,
        row.service_code ?? 'Unallocated', row.order_type ?? 'Unallocated', row.customer_id ?? 'Unallocated', row.operating_collections, row.cancelled_order_receipts, row.other_verified_receipts, row.gross_verified_receipts,
        row.operating_payment_count,row.cancelled_payment_count,row.other_payment_count,row.gross_payment_count,row.open_order_exceptional,row.submission_only_exceptional,row.integrity_exception,row.integrity_exception_count]),
    }
  }
  const original = operatingDataFor(dataset, report)
  if (!['daily-sales','service-performance','branch-performance','customer-activity'].includes(dataset)) return original
  const headers = [...original.headers, 'Cancelled-Order Receipts (PHP)', 'Other Verified Receipts Requiring Reconciliation (PHP)', 'Gross Verified Receipts (PHP)', 'Gross Receipt Count', 'Integrity Exception Count', 'Classification']
  const values = (match: (row: ReceiptPartition) => boolean): Cell[] => {
    if (!classified) return [null,null,null,null,null,'Legacy gross totals; corrected classification unavailable']
    const rows = classified.partitions.filter(match)
    const amount = (key: 'cancelled_order_receipts' | 'other_verified_receipts' | 'gross_verified_receipts') => rows.reduce((sum, row) => sum + receiptCentavos(row[key]), 0) / 100
    return [amount('cancelled_order_receipts'),amount('other_verified_receipts'),amount('gross_verified_receipts'),rows.reduce((sum,row)=>sum+row.gross_payment_count,0),rows.reduce((sum,row)=>sum+row.integrity_exception_count,0),'Operating collections exclude cancelled and other receipts; original payment dates retained']
  }
  const rows = original.rows.map(row => [...row,...values(partition => dataset === 'daily-sales' ? partition.activity_date === row[0]
    : dataset === 'service-performance' ? partition.service_code === row[0]
    : dataset === 'branch-performance' ? partition.branch_id === row[0]
    : partition.branch_id === row[0] && partition.customer_id === row[2])])
  if (classified && (dataset === 'service-performance' || dataset === 'customer-activity')) {
    const unallocated = dataset === 'service-performance'
      ? (row: ReceiptPartition) => row.service_code === null
      : (row: ReceiptPartition) => row.customer_id === null || !report.customer_activity.registered_customers.some(customer => customer.branch_id === row.branch_id && customer.customer_id === row.customer_id)
    if (classified.partitions.some(unallocated)) {
      const blank: Cell[] = original.headers.map(() => null)
      blank[0] = 'Unallocated'
      const unallocatedRows = classified.partitions.filter(unallocated)
      const operatingColumn = original.headers.indexOf(collectionLabel(classified) + ' (PHP)')
      const paymentColumn = original.headers.indexOf('Operating Payment Count')
      blank[operatingColumn] = unallocatedRows.reduce((sum, row) => sum + receiptCentavos(row.operating_collections), 0) / 100
      blank[paymentColumn] = unallocatedRows.reduce((sum, row) => sum + row.operating_payment_count, 0)
      rows.push([...blank,...values(unallocated)])
    }
  }
  return {headers,rows}
}

export async function GET(request: Request): Promise<Response> {
  await requireSuperAdmin()
  const params = new URL(request.url).searchParams
  for (const key of ['dataset', 'branch', 'from', 'to']) {
    if (params.getAll(key).length > 1) return new Response('Repeated report parameter.', { status: 400, headers: { 'Cache-Control': 'private, no-store' } })
  }
  const dataset = params.get('dataset')
  const from = params.get('from')
  const to = params.get('to')
  if (!dataset || !datasets.includes(dataset as Dataset) || !isISODate(from) || !isISODate(to) || from > to) {
    return new Response('Invalid report dataset or date range.', { status: 400, headers: { 'Cache-Control': 'private, no-store' } })
  }
  let branch: string | null
  try { branch = normalizeBranch(params.get('branch') ?? undefined) } catch {
    return new Response('Invalid branch scope.', { status: 400, headers: { 'Cache-Control': 'private, no-store' } })
  }
  const report = await getSuperAdminReport(branch, { mode: 'custom', startDate: from, endDate: to })
  if (dataset === 'receipt-reconciliation' && !report.financialReconciliation) return new Response('Receipt reconciliation is temporarily unavailable until the reporting update is applied.', { status: 503, headers: { 'Cache-Control': 'private, no-store' } })
  const { headers, rows } = dataFor(dataset as Dataset, report)
  const filename = `swiftpress-${dataset}-${from}-to-${to}.csv`
  return new Response(csv(headers, rows), { headers: {
    'Content-Type': 'text/csv; charset=utf-8',
    'Content-Disposition': `attachment; filename="${filename}"`,
    'Cache-Control': 'private, no-store',
    'X-Content-Type-Options': 'nosniff',
  } })
}
