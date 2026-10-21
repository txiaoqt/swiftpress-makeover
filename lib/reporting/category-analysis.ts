import type { BranchAdminReport } from '../staff/branch-admin-reports'
import type { SuperAdminReport } from '../super-admin/reporting-and-export'
import type { ReportCategoryId } from '../staff/selective-report-sections'

type SelectedCategory = Exclude<ReportCategoryId, 'full'>
type Analysis = { summary: string; introduction: string; findings: string[] }
type Activity = { name: string; received: number; completed: number }
type AnalysisData = {
  scope: string; start: string; end: string
  registered: { orders: number; revenue: number | null }
  walkIn: { orders: number; revenue: number | null }
  services: Activity[]; branches: Activity[]
  stock: string[]
  movements: { transactions: number; net: number; estimatedInk: boolean }[]
  tarpaulin: { received: number; completed: number; pieces: number; area: number }
}
const titles: Record<SelectedCategory, string> = {
  'registered-sales': 'Registered Sales', 'walk-in-sales': 'Walk-in Sales', service: 'Service',
  'branch-performance': 'Branch Performance', 'inventory-status': 'Inventory Status',
  'inventory-movement': 'Inventory Movement', 'tarpaulin-production': 'Tarpaulin Production',
}
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const percent = (part: number, total: number) => new Intl.NumberFormat('en-PH', { style: 'percent', maximumFractionDigits: 1 }).format(part / total)
const list = (values: string[]) => new Intl.ListFormat('en', { style: 'long', type: 'conjunction' }).format(values)
const amount = (available: boolean, value: number) => available && Number.isFinite(value) && value >= 0 ? value : null

// Role-specific adapters retain the authorized scope and gate every financial
// value with the existing reconciliation contract. No protected reads occur here.
function branchData(report: BranchAdminReport): AnalysisData {
  const available = report.financialReconciliation != null
  return {
    scope: report.report.branchName, start: report.report.startDate, end: report.report.endDate,
    registered: { orders: report.kpis.registeredOrders, revenue: amount(available, report.revenuePayments.byOrderType.registered) },
    walkIn: { orders: report.kpis.walkInOrders, revenue: amount(available, report.revenuePayments.byOrderType.walkIn) },
    services: report.servicePerformance.map(row => ({ name: row.serviceDisplayName, received: row.ordersReceived, completed: row.completedOrders })),
    branches: [{ name: report.report.branchName, received: report.kpis.ordersReceived, completed: report.kpis.completedOrders }],
    stock: report.inventoryStatus.map(row => row.stockStatus),
    movements: report.resourceUtilization.map(row => ({ transactions: row.transactionCount, net: row.netMovement,
      estimatedInk: row.itemCode.endsWith('_ink') && row.automaticConsumption > 0 })),
    tarpaulin: { received: report.tarpaulinProduction.ordersReceived, completed: report.tarpaulinProduction.completedOrders,
      pieces: report.tarpaulinProduction.piecesReceived, area: report.tarpaulinProduction.squareFeetReceived },
  }
}
function enterpriseData(report: SuperAdminReport): AnalysisData {
  const available = report.financialReconciliation != null
  return {
    scope: report.report.scope === 'all_branches' ? 'All branches' : report.report.selected_branch_name ?? 'Selected branch',
    start: report.report.start_date, end: report.report.end_date,
    registered: { orders: report.kpis.registered_orders, revenue: amount(available, report.revenue_payments.by_order_type.registered) },
    walkIn: { orders: report.kpis.walk_in_orders, revenue: amount(available, report.revenue_payments.by_order_type.walk_in) },
    services: report.service_performance.map(row => ({ name: row.service_display_name, received: row.orders_received, completed: row.completed_orders })),
    branches: report.branch_performance.map(row => ({ name: row.branch_name, received: row.orders_received, completed: row.completed_orders })),
    stock: report.inventory_status.map(row => row.stock_status),
    movements: report.resource_utilization.map(row => ({ transactions: row.transaction_count, net: row.net_movement,
      estimatedInk: row.item_code.endsWith('_ink') && row.automatic_consumption > 0 })),
    tarpaulin: { received: report.tarpaulin_production.orders_received, completed: report.tarpaulin_production.completed_orders,
      pieces: report.tarpaulin_production.pieces_received, area: report.tarpaulin_production.square_feet_received },
  }
}

function activityFinding(rows: Activity[], subject: 'service' | 'branch'): string {
  if (rows.length === 0) return `No ${subject} activity summaries were returned for this scope and period.`
  const total = rows.reduce((sum, row) => sum + row.received, 0)
  const completed = rows.reduce((sum, row) => sum + row.completed, 0)
  if (total === 0) return `No order intake was recorded across the ${rows.length} reported ${subject} entries; ${completed} orders were completed during the period. Zero intake alone is not evidence of poor performance.`
  if (rows.length === 1) return `${rows[0].name} recorded ${total} orders received and ${completed} orders completed. These describe intake and completion activity separately.`
  const highest = Math.max(...rows.map(row => row.received))
  const leaders = rows.filter(row => row.received === highest).map(row => row.name)
  return `${list(leaders)} ${leaders.length === 1 ? 'has' : 'share'} the highest recorded ${subject} intake at ${highest} orders${leaders.length > 1 ? ' each' : ''} (${percent(highest, total)} of the reported ${subject} intake per entry). This identifies the largest incoming workload, not a ranking of efficiency or service quality.`
}

function activitySummary(rows: Activity[], subject: 'service' | 'branch'): string {
  if (rows.length === 0) return `No ${subject} activity summaries were returned.`
  const total = rows.reduce((sum, row) => sum + row.received, 0)
  if (total === 0) return `No order intake was recorded across the reported ${subject} entries.`
  if (rows.length === 1) return `${rows[0].name} received ${total} orders within the reporting scope.`
  const highest = Math.max(...rows.map(row => row.received))
  const leaders = rows.filter(row => row.received === highest).map(row => row.name)
  return `${list(leaders)} ${leaders.length === 1 ? 'accounts' : 'each account'} for ${percent(highest, total)} of recorded ${subject} intake, the largest share in the selected scope.`
}

export function selectedReportAnalysis(categories: readonly SelectedCategory[], report: BranchAdminReport | SuperAdminReport,
  financial: (value: number) => string | number): Analysis {
  if (categories.length === 0 || new Set(categories).size !== categories.length || categories.some(id => !Object.hasOwn(titles, id))) {
    throw new Error('Report analysis requires a valid selected-category list.')
  }
  const data = 'servicePerformance' in report ? branchData(report) : enterpriseData(report)
  const chosen = new Set(categories)
  const summary: string[] = []
  const findings: string[] = []
  const purposes: string[] = []
  const money = (value: number | null) => value === null ? 'Temporarily unavailable' : financial(value)
  const bothSales = chosen.has('registered-sales') && chosen.has('walk-in-sales')
  if (bothSales) {
    const { registered, walkIn } = data
    const orders = registered.orders + walkIn.orders
    const distribution = orders > 0
      ? `Registered orders account for ${percent(registered.orders, orders)} and Walk-in orders for ${percent(walkIn.orders, orders)} of the ${orders} orders received across the two channels.`
      : 'Neither channel recorded orders received in the selected period.'
    summary.push(distribution)
    findings.push(`Sales channel mix: ${registered.orders} Registered and ${walkIn.orders} Walk-in orders were received. ${orders > 0 ? 'The intake shares indicate the relative demand served through each channel.' : 'No order-share comparison is defined when total intake is zero.'}`)
    if (registered.revenue === null || walkIn.revenue === null) {
      findings.push('Collected revenue: Temporarily unavailable. Financial comparisons and revenue shares are withheld because reconciled channel values are unavailable.')
    } else {
      const revenue = registered.revenue + walkIn.revenue
      findings.push(`Reconciled collected revenue is ${money(registered.revenue)} for Registered Sales and ${money(walkIn.revenue)} for Walk-in Sales. ${revenue > 0 ? `Their shares of combined channel collections are ${percent(registered.revenue, revenue)} and ${percent(walkIn.revenue, revenue)}, respectively.` : 'Both channels have zero collected revenue; revenue shares are undefined.'} Order shares measure intake, while revenue shares measure successful-payment collections; their timing can differ, so no payment-per-received-order average is inferred.`)
    }
    purposes.push('compare channel demand and reconciled collections as separate measures')
  }
  for (const category of categories) {
    switch (category) {
      case 'registered-sales':
      case 'walk-in-sales': {
        if (bothSales) break
        const label = titles[category]
        const channel = category === 'registered-sales' ? data.registered : data.walkIn
        summary.push(`${label} recorded ${channel.orders} orders received; collected revenue: ${money(channel.revenue)}.`)
        findings.push(`${label}: ${channel.orders > 0 ? 'The recorded intake measures demand through this channel.' : 'No orders were received; this alone does not indicate poor performance.'} Successful-payment collections are ${money(channel.revenue)}. Receipt timing may differ from order intake, so these figures do not establish an average payment per received order.`)
        purposes.push('review selected-channel demand and reconciled collections')
        break
      }
      case 'service': {
        summary.push(activitySummary(data.services, 'service'))
        findings.push(activityFinding(data.services, 'service'))
        purposes.push('identify the composition of incoming service workload')
        break
      }
      case 'branch-performance': {
        summary.push(activitySummary(data.branches, 'branch'))
        findings.push(activityFinding(data.branches, 'branch'))
        purposes.push('review the distribution of recorded branch activity')
        break
      }
      case 'inventory-status': {
        const out = data.stock.filter(status => status === 'out_of_stock').length
        const low = data.stock.filter(status => status === 'low_stock').length
        summary.push(data.stock.length ? `Current stock requires attention for ${out + low} of ${data.stock.length} item balances (${out} Out of Stock; ${low} Low Stock).` : 'No current inventory balances were returned.')
        findings.push(data.stock.length ? `Stock availability: ${out + low} balances (${percent(out + low, data.stock.length)}) meet the existing stock-alert definitions. ${out + low > 0 ? 'Review the listed affected balances for replenishment, using their actual base-unit quantities and thresholds.' : 'No returned balance is currently Low Stock or Out of Stock.'}` : 'Inventory availability cannot be assessed without returned balances.')
        purposes.push('identify current replenishment priorities')
        break
      }
      case 'inventory-movement': {
        const count = data.movements.reduce((sum, row) => sum + row.transactions, 0)
        summary.push(data.movements.length ? `Period inventory activity represents ${count} transactions across ${data.movements.length} item movement summaries.` : 'No inventory movement summaries were returned.')
        findings.push(data.movements.length ? `Movement pattern: ${data.movements.filter(row => row.net < 0).length} item balances have a negative net movement, ${data.movements.filter(row => row.net > 0).length} have a positive net movement and ${data.movements.filter(row => row.net === 0).length} have zero net movement. Negative net movement identifies stock reduction during the period, not an Out of Stock classification. Quantities remain in the base unit of each item and are not combined across unlike units.` : 'No inventory movement summaries were returned for the selected period.')
        if (data.movements.some(row => row.estimatedInk)) findings.push('Automatic ink consumption in the movement detail is a provisional material estimate, not a physical printer measurement.')
        purposes.push('review period stock-flow and reconciliation patterns')
        break
      }
      case 'tarpaulin-production': {
        const t = data.tarpaulin
        summary.push(`Tarpaulin intake comprises ${t.received} orders and ${quantity.format(t.area)} square feet.`)
        findings.push(`Tarpaulin workload: ${quantity.format(t.pieces)} pieces and ${quantity.format(t.area)} square feet were received; ${t.completed} orders were completed during the period. Intake area describes incoming production demand, not completed output or Standard queue capacity. ${t.received === 0 ? 'Zero intake alone does not indicate poor performance.' : ''}`.trim())
        purposes.push('assess incoming Tarpaulin production demand')
        break
      }
    }
  }
  if (chosen.has('inventory-status') && chosen.has('inventory-movement')) {
    findings.push('Read the current stock alerts alongside the period movement patterns when reviewing replenishment. The snapshot and activity cover different time bases; these data alone do not establish opening balances or the cause of a current shortage.')
  }
  if (chosen.has('service') || chosen.has('branch-performance') || chosen.has('tarpaulin-production')) {
    findings.push('Orders received and orders completed are separate period measures and may represent different cohorts; no completion rate is inferred.')
  }
  const timing = chosen.has('inventory-status')
    ? categories.length === 1 ? 'Inventory Status is a current snapshot at report generation, not a historical period balance.' : 'Inventory Status is a current snapshot at report generation; the other selected subjects describe period activity.'
    : 'The selected subjects describe activity within the reporting period.'
  return {
    summary: summary.join(' '),
    introduction: `This report covers ${list(categories.map(id => titles[id]))} for ${data.scope}, for ${data.start} to ${data.end}, inclusive (Asia/Manila). Its purpose is to ${list([...new Set(purposes)])}. ${timing}`,
    findings,
  }
}
