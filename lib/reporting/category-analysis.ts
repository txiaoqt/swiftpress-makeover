import type { BranchAdminReport } from '../staff/branch-admin-reports'
import type { SuperAdminReport } from '../super-admin/reporting-and-export'
import type { ReportCategoryId } from '../staff/selective-report-sections'

type Analysis = { summary: string; introduction: string; findings: string[] }
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })

// Only selected-category renderers call this helper. Financial formatting retains
// the caller's existing reconciliation/unavailable-value policy.
export function categoryAnalysis(category: ReportCategoryId, report: BranchAdminReport | SuperAdminReport,
  financial: (amount: number) => string | number): Analysis {
  const branch = 'servicePerformance' in report ? report : null
  const enterprise = 'service_performance' in report ? report : null
  const scope = branch ? branch.report.branchName : enterprise!.report.scope === 'all_branches'
    ? 'All branches' : enterprise!.report.selected_branch_name ?? 'Selected branch'
  const start = branch ? branch.report.startDate : enterprise!.report.start_date
  const end = branch ? branch.report.endDate : enterprise!.report.end_date
  const period = `${start} to ${end}, inclusive (Asia/Manila)`
  const introduction = (subject: string, purpose: string) =>
    `${subject} for ${scope}, covering ${period}. ${purpose}`
  const cohorts = 'Orders received and orders completed are separate period measures and may describe different order cohorts; they do not establish a completion rate.'
  switch (category) {
    case 'registered-sales':
    case 'walk-in-sales': {
      const registered = category === 'registered-sales'
      const label = registered ? 'Registered' : 'Walk-in'
      const orders = branch ? registered ? branch.kpis.registeredOrders : branch.kpis.walkInOrders
        : registered ? enterprise!.kpis.registered_orders : enterprise!.kpis.walk_in_orders
      const revenue = branch ? registered ? branch.revenuePayments.byOrderType.registered : branch.revenuePayments.byOrderType.walkIn
        : registered ? enterprise!.revenue_payments.by_order_type.registered : enterprise!.revenue_payments.by_order_type.walk_in
      return {
        summary: `${label} sales: orders received, ${orders}; collected revenue, ${financial(revenue)}.`,
        introduction: introduction(`${label} sales`, `This category supports review of the existing ${label} order channel and its successful-payment collections.`),
        findings: [orders === 0 ? `No ${label} orders were received during this period; this alone does not indicate poor performance.`
          : `${orders} ${label} orders were received during this period.`,
          `Collected revenue is ${financial(revenue)}, subject to the existing successful-payment and cancellation/exception rules. Receipt timing and order-received timing may differ; this summary contains no transaction-level detail.`],
      }
    }
    case 'service': {
      const rows = branch ? branch.servicePerformance.map(row => ({ name: row.serviceDisplayName, received: row.ordersReceived, completed: row.completedOrders, revenue: row.collectedRevenue }))
        : enterprise!.service_performance.map(row => ({ name: row.service_display_name, received: row.orders_received, completed: row.completed_orders, revenue: row.collected_revenue }))
      return { summary: `${rows.reduce((total, row) => total + row.received, 0)} orders were received and ${rows.reduce((total, row) => total + row.completed, 0)} orders were completed across ${rows.length} reported services. These are separate period measures.`,
        introduction: introduction('Service activity', 'This category supports production planning and review of the reported service mix.'),
        findings: [...(rows.length ? rows.map(row => `${row.name}: orders received, ${row.received}; orders completed, ${row.completed}; collected revenue, ${financial(row.revenue)}.`)
          : ['No service summaries were returned for this scope and period.']), cohorts] }
    }
    case 'branch-performance': {
      const rows = branch ? [{ name: branch.report.branchName, received: branch.kpis.ordersReceived, completed: branch.kpis.completedOrders, revenue: branch.kpis.collectedRevenue }]
        : enterprise!.branch_performance.map(row => ({ name: row.branch_name, received: row.orders_received, completed: row.completed_orders, revenue: row.collected_revenue }))
      return { summary: `${rows.reduce((total, row) => total + row.received, 0)} orders were received and ${rows.reduce((total, row) => total + row.completed, 0)} orders were completed across ${rows.length} reported branches. These are separate period measures.`,
        introduction: introduction('Branch performance', 'This category supports review of branch order activity and collected revenue without assigning unsupported performance rankings.'),
        findings: [...(rows.length ? rows.map(row => `${row.name}: orders received, ${row.received}; orders completed, ${row.completed}; collected revenue, ${financial(row.revenue)}.`)
          : ['No branch performance summaries were returned.']), cohorts, 'Zero activity alone does not indicate poor branch performance.'] }
    }
    case 'inventory-status': {
      const statuses = branch ? branch.inventoryStatus.map(row => row.stockStatus) : enterprise!.inventory_status.map(row => row.stock_status)
      return { summary: `The current inventory snapshot contains ${statuses.length} item balances: ${statuses.filter(status => status === 'out_of_stock').length} Out of Stock and ${statuses.filter(status => status === 'low_stock').length} Low Stock.`,
        introduction: `Inventory status for ${scope} at report generation. This is a current snapshot, not activity limited to ${period}. It supports replenishment review using authoritative base-unit balances and thresholds.`,
        findings: [statuses.length ? `${statuses.filter(status => status === 'in_stock').length} item balances are In Stock. Review the listed Low Stock and Out of Stock balances for replenishment.` : 'No inventory balances were returned for this scope.',
          'Stock classifications retain the database definitions. This snapshot does not establish historical stock levels or period consumption.'] }
    }
    case 'inventory-movement': {
      const rows = branch ? branch.resourceUtilization.map(row => ({ transactions: row.transactionCount, net: row.netMovement }))
        : enterprise!.resource_utilization.map(row => ({ transactions: row.transaction_count, net: row.net_movement }))
      return { summary: `${rows.reduce((total, row) => total + row.transactions, 0)} inventory transactions are represented across ${rows.length} item movement summaries.`,
        introduction: introduction('Inventory movements', 'This category supports reconciliation of restock, adjustments, interbranch transfers and automatic consumption in the base unit of each item.'),
        findings: [rows.length ? `${rows.filter(row => row.net > 0).length} item balances show a positive net movement, ${rows.filter(row => row.net < 0).length} show a negative net movement and ${rows.filter(row => row.net === 0).length} show zero net movement. Quantities remain item-specific and are not summed across unlike units.` : 'No inventory movement summaries were returned for this scope and period.',
          'Automatic ink consumption remains a provisional material estimate, not a physical printer measurement. Period movements are not current stock balances.'] }
    }
    case 'tarpaulin-production': {
      const data = branch ? branch.tarpaulinProduction : { ordersReceived: enterprise!.tarpaulin_production.orders_received,
        completedOrders: enterprise!.tarpaulin_production.completed_orders, piecesReceived: enterprise!.tarpaulin_production.pieces_received,
        squareFeetReceived: enterprise!.tarpaulin_production.square_feet_received }
      return { summary: `Tarpaulin production recorded ${data.ordersReceived} orders received and ${data.completedOrders} orders completed.`,
        introduction: introduction('Tarpaulin production', 'This category supports review of the separate Tarpaulin production lane and incoming physical workload.'),
        findings: [`Received workload totals ${quantity.format(data.piecesReceived)} pieces and ${quantity.format(data.squareFeetReceived)} square feet; these are intake measures, not completed output.`, cohorts,
          data.ordersReceived === 0 ? 'No Tarpaulin orders were received during this period; zero intake alone does not indicate poor performance.' : 'Tarpaulin activity is evaluated separately from Standard queue performance.'] }
    }
    default: throw new Error('Category analysis requires a selected report category.')
  }
}
