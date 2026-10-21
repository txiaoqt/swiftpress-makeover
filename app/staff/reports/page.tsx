import { selectedReportAnalysis } from '../../../lib/reporting/category-analysis'
import { CancelledOrders } from '../../../components/order/cancelled-orders'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import Link from 'next/link'
import Form from 'next/form'
import { collectionLabel, reportFinancialValue } from '../../../lib/payments/reporting-classification'

import { getBranchAdminContext } from '../../../lib/staff/branch-admin-workspace'
import { getBranchAdminReport, normalizeReportPeriod, parsePrintableReportPeriod, type BranchAdminReport } from '../../../lib/staff/branch-admin-reports'
import InventoryStatusTable from './inventory-status-table'
import { PrintReportControl } from './print-report-control'
import { CustomRangePanel } from './custom-range-panel'
import { SelectiveExportControl } from './selective-export-control'
import { parseReportCategories, parseReportSelection, reportCategories, type ReportCategorySelection, type ReportSectionId } from '../../../lib/staff/selective-report-sections'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

const currency = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
const financial = (report: BranchAdminReport, amount: number) => reportFinancialValue(report.financialReconciliation, amount, currency)
const financialCount = (report: BranchAdminReport, count: number) => reportFinancialValue(report.financialReconciliation, count)
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const reportDate = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium' })
const reportDateTime = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' })
const chartMonthLabels = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'] as const

function formatDate(value: string) { return reportDate.format(new Date(`${value}T00:00:00+08:00`)) }
function formatDuration(seconds: number | null) {
  if (seconds === null) return 'Not available'
  const minutes = Math.round(seconds / 60)
  if (minutes < 60) return `${minutes} min`
  return `${Math.floor(minutes / 60)} hr ${minutes % 60} min`
}
function stockLabel(value: 'out_of_stock' | 'low_stock' | 'in_stock') {
  return value === 'out_of_stock' ? 'Out of Stock' : value === 'low_stock' ? 'Low Stock' : 'In Stock'
}
function peakHour(value: number | null) {
  if (value === null) return 'No orders received in this period'
  const from = new Date(Date.UTC(2020, 0, 1, value))
  const to = new Date(Date.UTC(2020, 0, 1, value + 1))
  const formatter = new Intl.DateTimeFormat('en-PH', { hour: 'numeric', timeZone: 'UTC' })
  return `${formatter.format(from)}–${formatter.format(to)}`
}

function formatChartNumber(value: number) {
  const absoluteValue = Math.abs(value)
  const units = [
    { threshold: 1_000_000_000, suffix: 'B' },
    { threshold: 1_000_000, suffix: 'M' },
    { threshold: 1_000, suffix: 'K' },
  ] as const
  const unit = units.find(({ threshold }) => absoluteValue >= threshold)
  if (!unit) return Number.isInteger(value) ? String(value) : value.toFixed(1).replace(/\.0$/, '')
  return `${(value / unit.threshold).toFixed(1).replace(/\.0$/, '')}${unit.suffix}`
}

function formatChartCurrency(value: number) {
  const [whole, decimal] = Math.abs(value).toFixed(2).split('.')
  const groupedWhole = whole.replace(/\B(?=(\d{3})+(?!\d))/g, ',')
  return `${value < 0 ? '-' : ''}₱${groupedWhole}.${decimal}`
}

function formatChartDate(value: string) {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value)
  if (!match) return value
  const month = chartMonthLabels[Number(match[2]) - 1]
  return month ? `${month} ${Number(match[3])}` : value
}

function DailyTrendChart({ points, kind, accent = '#0f766e', areaAccent = '#99f6e4' }: { points: Array<{ date: string; value: number }>; kind: 'orders' | 'payments' | 'revenue'; accent?: string; areaAccent?: string }) {
  const width = 560
  const height = 140
  const left = 48
  const right = 18
  const top = 12
  const bottom = 34
  const chartWidth = width - left - right
  const chartHeight = height - top - bottom
  const metricTitle = kind === 'orders' ? 'Orders received' : kind === 'payments' ? 'Successful payments' : 'Collected revenue'
  const valueLabel = (value: number) => kind === 'revenue' ? `₱${formatChartNumber(value)}` : formatChartNumber(value)
  const pointValueLabel = (value: number) => kind === 'revenue' ? formatChartCurrency(value) : String(value)
  const actualMaximum = Math.max(0, ...points.map((point) => point.value))
  const rawStep = actualMaximum === 0 ? 1 : actualMaximum / 3
  const magnitude = 10 ** Math.floor(Math.log10(rawStep))
  const normalizedStep = rawStep / magnitude
  const tickStep = actualMaximum <= 3 && kind === 'orders' ? 1 : (normalizedStep <= 1 ? 1 : normalizedStep <= 2 ? 2 : normalizedStep <= 5 ? 5 : 10) * magnitude
  const maximum = actualMaximum === 0 ? 1 : Math.ceil(actualMaximum / tickStep) * tickStep
  const ticks = Array.from({ length: Math.round(maximum / tickStep) + 1 }, (_, index) => index * tickStep)
  const baseline = top + chartHeight

  if (points.length === 1) {
    const point = points[0]
    const barHeight = point.value === 0 ? 0 : Math.max(8, (point.value / maximum) * chartHeight)
    return <svg role="img" aria-label={`${metricTitle} for ${formatChartDate(point.date)}: ${pointValueLabel(point.value)}`} viewBox={`0 0 ${width} ${height}`} className="h-full w-full"><title>{`Single-day ${metricTitle.toLowerCase()}`}</title><line x1={left} y1={baseline} x2={width - right} y2={baseline} stroke="#cbd5e1"/><rect x={width / 2 - 32} y={baseline - barHeight} width="64" height={barHeight} rx="6" fill={accent} fillOpacity="0.78"/>{point.value === 0 ? <circle cx={width / 2} cy={baseline} r="4" fill={accent}/> : null}<text x={width / 2} y={Math.max(top + 12, baseline - barHeight - 8)} textAnchor="middle" className="fill-[#19285f] text-xs font-bold">{valueLabel(point.value)}</text><text x={width / 2} y={height - 10} textAnchor="middle" className="fill-slate-500 text-[11px]">{formatChartDate(point.date)}</text></svg>
  }

  const coordinates = points.map((point, index) => ({
    ...point,
    x: left + (points.length === 0 ? 0 : (index / Math.max(1, points.length - 1)) * chartWidth),
    y: top + chartHeight - (point.value / maximum) * chartHeight,
  }))
  const polyline = coordinates.map((point) => `${point.x},${point.y}`).join(' ')
  const area = coordinates.length === 0 ? '' : `M ${coordinates[0].x} ${baseline} L ${polyline} L ${coordinates.at(-1)?.x ?? left} ${baseline} Z`
  const labelStep = Math.max(1, Math.ceil(Math.max(1, points.length - 1) / 5))

  return <svg role="img" aria-label={`Daily ${metricTitle.toLowerCase()} across ${points.length} selected dates`} viewBox={`0 0 ${width} ${height}`} className="h-full w-full"><title>{`Daily ${metricTitle.toLowerCase()} for the selected period`}</title>{ticks.map((value) => { const y = top + chartHeight - (value / maximum) * chartHeight; return <g key={value}><line x1={left} y1={y} x2={width - right} y2={y} stroke={value === 0 ? '#cbd5e1' : '#e2e8f0'}/><text x={left - 8} y={y + 4} textAnchor="end" className="fill-slate-400 text-[10px]">{valueLabel(value)}</text></g> })}{area ? <path d={area} fill={areaAccent} fillOpacity="0.28"/> : null}<polyline points={polyline} fill="none" stroke={accent} strokeWidth="2.75" strokeLinejoin="round" strokeLinecap="round"/>{coordinates.map((point) => <circle key={point.date} cx={point.x} cy={point.y} r="3.5" fill={accent} stroke="white" strokeWidth="2"><title>{`${point.date}: ${pointValueLabel(point.value)}`}</title></circle>)}{coordinates.map((point, index) => index === 0 || index === points.length - 1 || index % labelStep === 0 ? <text key={point.date} x={point.x} y={height - 10} textAnchor={index === 0 ? 'start' : index === points.length - 1 ? 'end' : 'middle'} className="fill-slate-500 text-[10px]">{formatChartDate(point.date)}</text> : null)}</svg>
}

function Section({ number, title, subtitle, compact = false, children }: { number: number; title: string; subtitle?: string; compact?: boolean; children: React.ReactNode }) {
  return <section id={`report-section-${number}`} aria-labelledby={`section-${number}`} className={`staff-report-section mt-8 scroll-mt-[9rem] rounded-2xl border border-slate-200 bg-white shadow-sm ${compact ? 'px-5 pb-6 pt-5 sm:p-6' : 'p-5 sm:p-6'}`}>
    <p className="text-xs font-bold uppercase tracking-[0.14em] text-teal-700">Section {number}</p>
    <h2 id={`section-${number}`} className="mt-1 text-xl font-extrabold text-[#19285f]">{title}</h2>
    {subtitle ? <p className="mt-1 text-sm text-slate-500">{subtitle}</p> : null}
    <div className={compact ? 'mt-4' : 'mt-5'}>{children}</div>
  </section>
}

function ReportSectionIcon({ number }: { number: number }) {
  const paths: Record<number, React.ReactNode> = {
    1: <><path d="M4 19V9M10 19V5M16 19v-7M3 21h18"/></>,
    2: <><rect x="5" y="3" width="14" height="18" rx="2"/><path d="M9 8h6M9 12h6M9 16h4"/></>,
    3: <><circle cx="9" cy="8" r="3"/><path d="M3.5 19a5.5 5.5 0 0 1 11 0M16 4.5a3 3 0 0 1 0 5.8M16.5 14a5 5 0 0 1 4 5"/></>,
    4: <><circle cx="12" cy="12" r="9"/><path d="M9 7v10M9 7h4a3 3 0 0 1 0 6H9M7 10h7"/></>,
    5: <><path d="m3 7 9-4 9 4-9 4-9-4Z"/><path d="m3 7 9 4 9-4v10l-9 4-9-4V7ZM12 11v10"/></>,
    6: <><ellipse cx="12" cy="5" rx="8" ry="3"/><path d="M4 5v6c0 1.7 3.6 3 8 3s8-1.3 8-3V5M4 11v6c0 1.7 3.6 3 8 3s8-1.3 8-3v-6"/></>,
    7: <><path d="m4 7 8-4 8 4-8 4-8-4Z"/><path d="M4 7v10l8 4 8-4V7M12 11v10"/></>,
    8: <><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></>,
    9: <><rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="9" r="2"/><path d="m4 17 5-5 4 4 3-3 4 4"/></>,
    10: <><path d="M6 3h9l3 3v15H6z"/><path d="M15 3v4h4M9 12h6M9 16h4"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-[18px] shrink-0 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round">{paths[number]}</svg>
}

function TableWrap({ children }: { children: React.ReactNode }) {
  return <div className="overflow-x-auto rounded-xl border border-slate-200">{children}</div>
}

function observations(report: BranchAdminReport) {
  const activeServices = report.servicePerformance.filter((service) => service.ordersReceived > 0)
  const frequent = [...activeServices].sort((a, b) => b.ordersReceived - a.ordersReceived || a.serviceDisplayName.localeCompare(b.serviceDisplayName))[0]
  const revenueService = [...report.servicePerformance].filter((service) => service.collectedRevenue > 0)
    .sort((a, b) => b.collectedRevenue - a.collectedRevenue || a.serviceDisplayName.localeCompare(b.serviceDisplayName))[0]
  const methods = [
    ['Cash', report.revenuePayments.byPaymentMethod.cash] as const,
    ['Counter GCash', report.revenuePayments.byPaymentMethod.gcashCounter] as const,
    ['Online GCash', report.revenuePayments.byPaymentMethod.gcashOnline] as const,
  ].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
  return [
    frequent ? `${frequent.serviceDisplayName} was the most frequently ordered service with ${frequent.ordersReceived} order${frequent.ordersReceived === 1 ? '' : 's'}.` : 'No service orders were received in the selected period.',
    !report.financialReconciliation ? 'Service revenue is temporarily unavailable.' : revenueService ? `${revenueService.serviceDisplayName} contributed the highest collected revenue at ${financial(report, revenueService.collectedRevenue)}.` : 'No successful paid revenue was recorded in the selected period.',
    `${report.kpis.lowStockItems} inventory item${report.kpis.lowStockItems === 1 ? ' is' : 's are'} currently at or below the minimum stock threshold.`,
    !report.financialReconciliation ? 'Revenue by Payment Method is temporarily unavailable.' : methods[0][1] > 0 ? `${methods[0][0]} contributed the highest collected payment-method revenue at ${financial(report, methods[0][1])}.` : 'No payment method contributed collected revenue in the selected period.',
    report.orderOperations.peakOrderingHour === null ? 'No peak ordering hour is available for this period.' : `The peak ordering hour was ${peakHour(report.orderOperations.peakOrderingHour)} (Asia/Manila).`,
  ]
}

function formalFindings(report: BranchAdminReport) {
  const activeServices = report.servicePerformance.filter((service) => service.ordersReceived > 0)
  const highestVolume = [...activeServices].sort((a, b) => b.ordersReceived - a.ordersReceived || a.serviceDisplayName.localeCompare(b.serviceDisplayName))[0]
  const highestRevenue = [...report.servicePerformance].filter((service) => service.collectedRevenue > 0)
    .sort((a, b) => b.collectedRevenue - a.collectedRevenue || a.serviceDisplayName.localeCompare(b.serviceDisplayName))[0]
  const paymentMethods = [
    ['Cash', report.revenuePayments.byPaymentMethod.cash] as const,
    ['Counter GCash', report.revenuePayments.byPaymentMethod.gcashCounter] as const,
    ['Online GCash', report.revenuePayments.byPaymentMethod.gcashOnline] as const,
  ].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
  const status = report.orderOperations.currentStatusCounts

  return [
    highestVolume
      ? `${highestVolume.serviceDisplayName} recorded the highest order volume with ${highestVolume.ordersReceived} order${highestVolume.ordersReceived === 1 ? '' : 's'}.`
      : 'No service orders were received during the selected period.',
    !report.financialReconciliation ? 'Service revenue is temporarily unavailable.' : highestRevenue
      ? `${highestRevenue.serviceDisplayName} recorded the highest collected service revenue at ${financial(report, highestRevenue.collectedRevenue)}.`
      : 'No successful paid revenue was recorded during the selected period.',
    `${status.processing} order${status.processing === 1 ? ' was' : 's were'} Processing and ${status.readyForClaiming} order${status.readyForClaiming === 1 ? ' was' : 's were'} Ready for Claiming at report generation.`,
    !report.financialReconciliation ? 'Revenue by Payment Method is temporarily unavailable.' : paymentMethods[0][1] > 0
      ? `${paymentMethods[0][0]} contributed the highest collected payment-method revenue at ${financial(report, paymentMethods[0][1])}.`
      : 'No payment method contributed collected revenue during the selected period.',
    report.kpis.lowStockItems > 0
      ? `${report.kpis.lowStockItems} inventory item${report.kpis.lowStockItems === 1 ? ' was' : 's were'} at or below the configured minimum threshold.`
      : 'No inventory item was at or below its configured minimum threshold.',
    report.queuePerformance.currentQueueCount > 0
      ? `${report.queuePerformance.currentQueueCount} order${report.queuePerformance.currentQueueCount === 1 ? ' was' : 's were'} waiting in the Standard queue at report generation.`
      : 'No order was waiting in the Standard queue at report generation.',
  ]
}

function managementActions(report: BranchAdminReport) {
  const actions: string[] = []
  const highestVolume = [...report.servicePerformance]
    .filter((service) => service.ordersReceived > 0)
    .sort((a, b) => b.ordersReceived - a.ordersReceived || a.serviceDisplayName.localeCompare(b.serviceDisplayName))[0]
  const ready = report.orderOperations.currentStatusCounts.readyForClaiming

  if (ready > 0) actions.push(`Follow up on the timely release or claiming of the ${ready} order${ready === 1 ? '' : 's'} currently Ready for Claiming.`)
  if (report.kpis.lowStockItems > 0) {
    actions.push(`Prioritize replenishment review for the ${report.kpis.lowStockItems} inventory item${report.kpis.lowStockItems === 1 ? '' : 's'} at or below configured minimum thresholds.`)
  } else {
    actions.push('No immediate threshold-triggered replenishment is indicated; continue routine inventory monitoring.')
  }
  if (report.queuePerformance.currentQueueCount > 0) actions.push(`Monitor the ${report.queuePerformance.currentQueueCount} waiting Standard order${report.queuePerformance.currentQueueCount === 1 ? '' : 's'} and current queue performance.`)
  if (highestVolume) actions.push(`Monitor ${highestVolume.serviceDisplayName} workload and the availability of its applicable consumables because it recorded the highest order volume in the selected period.`)
  if (actions.length < 3) actions.push('Continue routine review of operational status, service activity, and inventory records.')
  return actions
}

function FormalSection({ number, title, children }: { number: number; title: string; children: React.ReactNode }) {
  return <section className="staff-formal-section" aria-labelledby={`formal-section-${number}`}>
    <h2 id={`formal-section-${number}`}>{number}. {title}</h2>
    {children}
  </section>
}

function FormalTable({ children, label, className = '' }: { children: React.ReactNode; label: string; className?: string }) {
  return <div className={`staff-formal-table-wrap${className ? ` ${className}` : ''}`}><table aria-label={label}>{children}</table></div>
}

function FormalPrintReport({ shopName, report, preparedBy, documentTitle, returnUrl }: { shopName: string; report: BranchAdminReport; preparedBy: string; documentTitle: string; returnUrl: string }) {
  const status = report.orderOperations.currentStatusCounts
  const customerPhrase = `${report.kpis.uniqueRegisteredCustomers} registered customer${report.kpis.uniqueRegisteredCustomers === 1 ? '' : 's'} and ${report.kpis.walkInCustomerVisits} Walk-In customer visit${report.kpis.walkInCustomerVisits === 1 ? '' : 's'}`
  const mostFrequent = [...report.servicePerformance].sort((a, b) => b.ordersReceived - a.ordersReceived || a.serviceDisplayName.localeCompare(b.serviceDisplayName))[0]
  const movementTransactionCount = report.resourceUtilization.reduce(
    (total, item) => total + item.transactionCount,
    0,
  )

  return <main className="staff-report-print px-4 py-8 sm:px-6">
    <div className="mx-auto max-w-5xl">
      <PrintReportControl returnUrl={returnUrl} title={documentTitle} />
      <article className="staff-report-document staff-formal-report">
        <header className="staff-formal-cover">
          <p className="staff-formal-brand">{shopName}</p>
          <h1>Branch Performance &amp; Operations Report</h1>
          <p className="staff-formal-classification">Internal Management Report</p>
          <dl className="staff-formal-metadata">
            <div><dt>Branch</dt><dd>{report.report.branchName}</dd></div>
            <div><dt>Branch address</dt><dd>{report.report.branchAddress}</dd></div>
            <div><dt>Reporting period</dt><dd>{formatDate(report.report.startDate)} – {formatDate(report.report.endDate)}</dd></div>
            <div><dt>Generated</dt><dd>{reportDateTime.format(new Date(report.report.generatedAt))} (Asia/Manila)</dd></div>
            <div><dt>Prepared by</dt><dd>{preparedBy}</dd></div>
            <div><dt>Currency</dt><dd>Philippine Peso (PHP)</dd></div>
          </dl>
        </header>

        <section className="staff-formal-summary" aria-labelledby="formal-summary-heading">
          <h2 id="formal-summary-heading">Executive Summary</h2>
          <p>For {formatDate(report.report.startDate)} through {formatDate(report.report.endDate)}, {report.report.branchName} received <strong>{report.kpis.ordersReceived}</strong> orders, completed <strong>{report.kpis.completedOrders}</strong>, and recorded <strong>{financial(report, report.kpis.collectedRevenue)}</strong> in collected revenue. {mostFrequent && mostFrequent.ordersReceived > 0 ? `${mostFrequent.serviceDisplayName} had the highest order volume. ` : 'No service orders were received. '}Customer activity comprised {customerPhrase}. At report generation, <strong>{report.kpis.lowStockItems}</strong> inventory item{report.kpis.lowStockItems === 1 ? ' was' : 's were'} at or below the configured minimum threshold.</p>
        </section>

        <FormalSection number={1} title="Introduction and Report Purpose">
          <p>This report presents the operational, sales, service, inventory, and production performance of {report.report.branchName} for {formatDate(report.report.startDate)} through {formatDate(report.report.endDate)}. It is intended to support branch-level management review using authoritative {shopName} operational records.</p>
        </FormalSection>

        <FormalSection number={2} title="Key Findings and Management Analysis">
          <ol className="staff-formal-findings">{formalFindings(report).map((finding) => <li key={finding}>{finding}</li>)}</ol>
        </FormalSection>

        <FormalSection number={3} title="Operational Performance">
          <FormalTable label="Operational performance summary"><thead><tr><th>Selected-period measure</th><th>Value</th><th>Current status</th><th>Value</th></tr></thead><tbody>
            <tr><td>Orders received</td><td>{report.kpis.ordersReceived}</td><td>Pending</td><td>{status.pending}</td></tr>
            <tr><td>Confirmed orders</td><td>{report.kpis.confirmedOrders}</td><td>Confirmed</td><td>{status.confirmed}</td></tr>
            <tr><td>Completed orders</td><td>{report.kpis.completedOrders}</td><td>Processing</td><td>{status.processing}</td></tr>
            <tr><td>Released orders</td><td>{report.kpis.releasedOrders}</td><td>Ready for Claiming</td><td>{status.readyForClaiming}</td></tr>
            <tr><td>Total customers served</td><td>{report.kpis.totalCustomersServed}</td><td>Active orders</td><td>{report.kpis.activeOrders}</td></tr>
          </tbody></FormalTable>
          <p>Peak ordering hour: <strong>{peakHour(report.orderOperations.peakOrderingHour)}</strong>. Customer totals include {report.customerActivity.uniqueRegisteredCustomers} unique registered customer{report.customerActivity.uniqueRegisteredCustomers === 1 ? '' : 's'} and {report.customerActivity.walkInCustomerVisits} Walk-In visit{report.customerActivity.walkInCustomerVisits === 1 ? '' : 's'}.</p>
        </FormalSection>

        <FormalSection number={4} title="Financial Performance">
          <FormalTable label="Financial performance summary"><thead><tr><th>Measure</th><th>Amount / Count</th><th>Revenue source</th><th>Collected revenue</th></tr></thead><tbody>
            <tr><td>Total collected revenue</td><td>{financial(report, report.revenuePayments.collectedRevenue)}</td><td>Cash</td><td>{financial(report, report.revenuePayments.byPaymentMethod.cash)}</td></tr>
            <tr><td>Successful payments</td><td>{financialCount(report, report.revenuePayments.successfulPaymentCount)}</td><td>Counter GCash</td><td>{financial(report, report.revenuePayments.byPaymentMethod.gcashCounter)}</td></tr>
            <tr><td>Average order value</td><td>{financial(report, report.revenuePayments.averageOrderValue)}</td><td>Online GCash</td><td>{financial(report, report.revenuePayments.byPaymentMethod.gcashOnline)}</td></tr>
            <tr><td>Registered-order revenue</td><td>{financial(report, report.revenuePayments.byOrderType.registered)}</td><td>Walk-In-order revenue</td><td>{financial(report, report.revenuePayments.byOrderType.walkIn)}</td></tr>
          </tbody></FormalTable>
        </FormalSection>

        <FormalSection number={5} title="Service Performance">
          <FormalTable label="Service performance summary"><thead><tr><th>Service</th><th>Orders</th><th>Completed</th><th>Collected revenue</th></tr></thead><tbody>{report.servicePerformance.map((service) => <tr key={service.serviceCode}><td>{service.serviceDisplayName}</td><td>{service.ordersReceived}</td><td>{service.completedOrders}</td><td>{financial(report, service.collectedRevenue)}</td></tr>)}</tbody></FormalTable>
          <p>Detailed service shares, payment counts, average values, and output quantities are provided in Appendix B.</p>
        </FormalSection>

        <FormalSection number={6} title="Inventory & Resource Utilization">
          <FormalTable label="Inventory and resource utilization summary"><thead><tr><th>Measure</th><th>Value</th><th>Measure</th><th>Value</th></tr></thead><tbody>
            <tr><td>Inventory items reported</td><td>{report.inventoryStatus.length}</td><td>Items at/below threshold</td><td>{report.kpis.lowStockItems}</td></tr>
            <tr><td>Inventory transactions</td><td>{movementTransactionCount}</td><td>Items with movement</td><td>{report.resourceUtilization.length}</td></tr>
          </tbody></FormalTable>
          <p>Detailed movements and current stock status are provided in Appendices C and D. Movement totals remain expressed in each item’s base unit and are not combined across unlike units.</p>
        </FormalSection>

        <FormalSection number={7} title="Queue & Production Performance">
          <FormalTable label="Standard queue performance"><thead><tr><th>Standard queue measure</th><th>Value</th><th>Timing measure</th><th>Value</th></tr></thead><tbody>
            <tr><td>Queue entries in period</td><td>{report.queuePerformance.queueEntries}</td><td>Average queue wait</td><td>{formatDuration(report.queuePerformance.averageQueueWaitSeconds)}</td></tr>
            <tr><td>Current queue count</td><td>{report.queuePerformance.currentQueueCount}</td><td>Longest queue wait</td><td>{formatDuration(report.queuePerformance.longestQueueWaitSeconds)}</td></tr>
            <tr><td>Current Processing orders</td><td>{status.processing}</td><td>Average job duration</td><td>{formatDuration(report.queuePerformance.averageJobDurationSeconds)}</td></tr>
            <tr><td>Current Ready orders</td><td>{status.readyForClaiming}</td><td>Average confirmation-to-ready</td><td>{formatDuration(report.queuePerformance.averageConfirmationToReadySeconds)}</td></tr>
          </tbody></FormalTable>
          <h3>Tarpaulin production</h3>
          <FormalTable label="Tarpaulin production summary"><thead><tr><th>Orders received</th><th>Completed</th><th>Pieces received</th><th>Area received</th></tr></thead><tbody><tr><td>{report.tarpaulinProduction.ordersReceived}</td><td>{report.tarpaulinProduction.completedOrders}</td><td>{report.tarpaulinProduction.piecesReceived}</td><td>{quantity.format(report.tarpaulinProduction.squareFeetReceived)} sq ft</td></tr></tbody></FormalTable>
          <p>Tarpaulin uses its separate production lane and is excluded from Standard queue figures.</p>
        </FormalSection>

        <FormalSection number={8} title="Conclusion">
          <p>During the selected period, the branch received {report.kpis.ordersReceived} orders, completed {report.kpis.completedOrders}, and collected {financial(report, report.kpis.collectedRevenue)}. At report generation, {status.processing} order{status.processing === 1 ? ' remained' : 's remained'} Processing, {status.readyForClaiming} {status.readyForClaiming === 1 ? 'was' : 'were'} Ready for Claiming, and {report.queuePerformance.currentQueueCount} {report.queuePerformance.currentQueueCount === 1 ? 'was' : 'were'} waiting in the Standard queue. The current inventory snapshot identified {report.kpis.lowStockItems} item{report.kpis.lowStockItems === 1 ? '' : 's'} at or below minimum threshold.</p>
        </FormalSection>

        <FormalSection number={9} title="Recommendations / Management Actions">
          <ol className="staff-formal-findings">{managementActions(report).map((action) => <li key={action}>{action}</li>)}</ol>
        </FormalSection>

        <section className="staff-formal-appendix"><h2>Appendix A — Daily Sales</h2><FormalTable label="Daily sales detail"><thead><tr><th>Date</th><th>Orders received</th><th>Successful payments</th><th>Collected revenue</th></tr></thead><tbody>{report.dailySales.map((row) => <tr key={row.date}><td>{formatDate(row.date)}</td><td>{row.ordersReceived}</td><td>{financialCount(report, row.successfulPayments)}</td><td>{financial(report, row.collectedRevenue)}</td></tr>)}</tbody><tfoot><tr><th>Selected-period total</th><th>{report.kpis.ordersReceived}</th><th>{financialCount(report, report.kpis.successfulPaymentCount)}</th><th>{financial(report, report.kpis.collectedRevenue)}</th></tr></tfoot></FormalTable></section>

        <section className="staff-formal-appendix"><h2>Appendix B — Service Detail</h2><FormalTable label="Service volume detail"><thead><tr><th>Service</th><th>Orders</th><th>Share</th><th>Completed</th><th>Received output</th></tr></thead><tbody>{report.servicePerformance.map((service) => <tr key={service.serviceCode}><td>{service.serviceDisplayName}</td><td>{service.ordersReceived}</td><td>{service.percentageOfOrders.toFixed(2)}%</td><td>{service.completedOrders}</td><td>{service.outputQuantity === null ? 'Not available' : `${quantity.format(service.outputQuantity)} ${service.outputUnit}`}</td></tr>)}</tbody></FormalTable><FormalTable label="Service revenue detail"><thead><tr><th>Service</th><th>Successful payments</th><th>Collected revenue</th><th>Average order value</th></tr></thead><tbody>{report.servicePerformance.map((service) => <tr key={service.serviceCode}><td>{service.serviceDisplayName}</td><td>{financialCount(report, service.successfulPayments)}</td><td>{financial(report, service.collectedRevenue)}</td><td>{financial(report, service.averageOrderValue)}</td></tr>)}</tbody></FormalTable></section>

        <section className="staff-formal-appendix"><h2>Appendix C — Inventory Movements</h2>{report.resourceUtilization.length ? <><FormalTable label="Inventory movement quantities" className="staff-inventory-movement-table"><thead><tr><th>Item / base unit</th><th>Restocked</th><th>Adjustment</th><th>System Adjustment</th><th>Transfer Dispatch</th><th>Transfer Receipt</th><th>Transfer Return</th><th>Consumption</th><th>Net movement</th></tr></thead><tbody>{report.resourceUtilization.map((item) => <tr key={item.itemCode}><td>{item.itemDisplayName}<small>{item.baseUnit}</small></td><td>{quantity.format(item.manualRestock)}</td><td>{quantity.format(item.manualAdjustment)}</td><td>{quantity.format(item.systemAdjustment)}</td><td>{quantity.format(item.transferDispatch)}</td><td>{quantity.format(item.transferReceipt)}</td><td>{quantity.format(item.transferReturn)}</td><td>{quantity.format(item.automaticConsumption)}</td><td>{quantity.format(item.netMovement)}</td></tr>)}</tbody></FormalTable><FormalTable label="Inventory movement reporting detail"><thead><tr><th>Item</th><th>Reporting-unit consumption</th><th>Transaction count</th></tr></thead><tbody>{report.resourceUtilization.map((item) => <tr key={item.itemCode}><td>{item.itemDisplayName}</td><td>{item.consumptionInReportingUnit === null ? 'Not configured' : `${quantity.format(item.consumptionInReportingUnit)} ${item.reportingUnit}`}</td><td>{item.transactionCount}</td></tr>)}</tbody></FormalTable></> : <p>No inventory movements were recorded during the selected period.</p>}</section>

        <section className="staff-formal-appendix"><h2>Appendix D — Inventory Status</h2><p>Current snapshot at report generation; not limited to the selected period.</p><FormalTable label="Inventory status detail"><thead><tr><th>Item</th><th>Unit</th><th>On hand</th><th>Minimum</th><th>Status</th></tr></thead><tbody>{report.inventoryStatus.map((item) => <tr key={item.itemCode}><td>{item.itemDisplayName}</td><td>{item.baseUnit}{item.reportingUnit ? ` / ${item.reportingUnit}` : ''}</td><td>{quantity.format(item.quantityOnHand)}</td><td>{quantity.format(item.minimumThreshold)}</td><td>{stockLabel(item.stockStatus)}</td></tr>)}</tbody></FormalTable></section>

        <CancelledOrders history={report.cancelledOrders ?? null} printMode/>
        <footer className="staff-formal-notes"><h2>Report Notes</h2><ul>
          <li>Current Snapshot values represent branch state at report generation and are not limited to the selected reporting period.</li>
          <li>Collected Revenue includes successful, nonexceptional payments on noncancelled orders, using original payment dates in Asia/Manila. Average Order Value uses noncancelled operational quotations.</li>
          <li>Walk-In Customer Visits represent order/session visits, not unique physical people.</li>
          <li>Material utilization is derived from inventory records and configured consumption rules, not physical printer-sensor measurements.</li>
          <li>Business-event dates use Asia/Manila calendar dates.</li>
        </ul><p><strong>Internal management report; not an accounting financial statement.</strong></p></footer>
      </article>
    </div>
  </main>
}

function SelectivePrintReport({ shopName, report, preparedBy, documentTitle, returnUrl, sections }: {
  shopName: string; report: BranchAdminReport; preparedBy: string; documentTitle: string; returnUrl: string; sections: ReportSectionId[]
}) {
  const chosen = new Set(sections)
  const status = report.orderOperations.currentStatusCounts
  const movementCount = report.resourceUtilization.reduce((total, item) => total + item.transactionCount, 0)
  return <main className="staff-report-print px-4 py-8 sm:px-6"><div className="mx-auto max-w-5xl">
    <PrintReportControl returnUrl={returnUrl} title={documentTitle} />
    <article className="staff-report-document staff-formal-report">
      <header className="staff-formal-cover">
        <p className="staff-formal-brand">{shopName}</p>
        <h1>Selected Branch Report Sections</h1>
        <p className="staff-formal-classification">Internal Management Report</p>
        <dl className="staff-formal-metadata">
          <div><dt>Branch</dt><dd>{report.report.branchName}</dd></div>
          <div><dt>Branch address</dt><dd>{report.report.branchAddress}</dd></div>
          <div><dt>Reporting period</dt><dd>{formatDate(report.report.startDate)} – {formatDate(report.report.endDate)}</dd></div>
          <div><dt>Generated</dt><dd>{reportDateTime.format(new Date(report.report.generatedAt))} (Asia/Manila)</dd></div>
          <div><dt>Prepared by</dt><dd>{preparedBy}</dd></div>
        </dl>
      </header>
      {chosen.has('kpis') && <FormalSection number={1} title="Key Performance Indicators">
        <FormalTable label="Key performance indicators"><thead><tr><th>Selected-period measure</th><th>Value</th><th>Current snapshot</th><th>Value</th></tr></thead><tbody>
          <tr><td>Orders received</td><td>{report.kpis.ordersReceived}</td><td>Active orders</td><td>{report.kpis.activeOrders}</td></tr>
          <tr><td>Completed orders</td><td>{report.kpis.completedOrders}</td><td>Current Standard queue</td><td>{report.kpis.currentQueueCount}</td></tr>
          <tr><td>Successful payments</td><td>{financialCount(report, report.kpis.successfulPaymentCount)}</td><td>Low-stock items</td><td>{report.kpis.lowStockItems}</td></tr>
          <tr><td>Collected revenue</td><td>{financial(report, report.kpis.collectedRevenue)}</td><td>Released orders</td><td>{report.kpis.releasedOrders}</td></tr>
          <tr><td>Average order value</td><td>{financial(report, report.kpis.averageOrderValue)}</td><td>Total customers served</td><td>{report.kpis.totalCustomersServed}</td></tr>
          <tr><td>Registered orders</td><td>{report.kpis.registeredOrders}</td><td>Walk-In orders</td><td>{report.kpis.walkInOrders}</td></tr>
        </tbody></FormalTable>
        <p>Current snapshot values describe branch state at report generation, not the selected period.</p>
      </FormalSection>}
      {chosen.has('orders') && <FormalSection number={2} title="Order Operations">
        <FormalTable label="Order operations"><thead><tr><th>Measure</th><th>Value</th><th>Current status</th><th>Value</th></tr></thead><tbody>
          <tr><td>Orders received</td><td>{report.kpis.ordersReceived}</td><td>Pending</td><td>{status.pending}</td></tr>
          <tr><td>Confirmed orders</td><td>{report.kpis.confirmedOrders}</td><td>Confirmed</td><td>{status.confirmed}</td></tr>
          <tr><td>Completed orders</td><td>{report.kpis.completedOrders}</td><td>Processing</td><td>{status.processing}</td></tr>
          <tr><td>Released orders</td><td>{report.kpis.releasedOrders}</td><td>Ready for Claiming</td><td>{status.readyForClaiming}</td></tr>
        </tbody></FormalTable>
        <p>Peak ordering hour: {peakHour(report.orderOperations.peakOrderingHour)}.</p>
      </FormalSection>}
      {chosen.has('customers') && <FormalSection number={3} title="Customer Activity">
        <FormalTable label="Customer activity"><thead><tr><th>Measure</th><th>Selected-period value</th></tr></thead><tbody>
          <tr><td>Total customers served</td><td>{report.customerActivity.totalCustomersServed}</td></tr>
          <tr><td>Unique registered customers</td><td>{report.customerActivity.uniqueRegisteredCustomers}</td></tr>
          <tr><td>Walk-In customer visits</td><td>{report.customerActivity.walkInCustomerVisits}</td></tr>
        </tbody></FormalTable>
        <p>Walk-In visits count order or session visits, not unique physical people.</p>
      </FormalSection>}
      {chosen.has('revenue') && <FormalSection number={4} title="Revenue & Payments">
        <FormalTable label="Revenue and payments"><thead><tr><th>Measure</th><th>Amount / count</th><th>Revenue source</th><th>Amount</th></tr></thead><tbody>
          <tr><td>Collected revenue</td><td>{financial(report, report.revenuePayments.collectedRevenue)}</td><td>Cash</td><td>{financial(report, report.revenuePayments.byPaymentMethod.cash)}</td></tr>
          <tr><td>Successful payments</td><td>{financialCount(report, report.revenuePayments.successfulPaymentCount)}</td><td>Counter GCash</td><td>{financial(report, report.revenuePayments.byPaymentMethod.gcashCounter)}</td></tr>
          <tr><td>Average order value</td><td>{financial(report, report.revenuePayments.averageOrderValue)}</td><td>Online GCash</td><td>{financial(report, report.revenuePayments.byPaymentMethod.gcashOnline)}</td></tr>
          <tr><td>Registered-order revenue</td><td>{financial(report, report.revenuePayments.byOrderType.registered)}</td><td>Walk-In-order revenue</td><td>{financial(report, report.revenuePayments.byOrderType.walkIn)}</td></tr>
        </tbody></FormalTable>
      </FormalSection>}
      {chosen.has('services') && <FormalSection number={5} title="Service Performance">
        <p>Detailed service volume, revenue, output, and payment measures are listed in Service Detail below.</p>
      </FormalSection>}
      {chosen.has('resources') && <FormalSection number={6} title="Resource Utilization">
        <p>{movementCount} inventory transaction{movementCount === 1 ? '' : 's'} across {report.resourceUtilization.length} item{report.resourceUtilization.length === 1 ? '' : 's'} with movement in this period. Detailed base-unit movements appear in Inventory Movements below.</p>
      </FormalSection>}
      {chosen.has('inventory') && <FormalSection number={7} title="Inventory Status">
        <p>Current branch snapshot: {report.inventoryStatus.length} item{report.inventoryStatus.length === 1 ? '' : 's'} reported; {report.kpis.lowStockItems} at or below the configured minimum threshold. Item details appear in Inventory Status Detail below.</p>
      </FormalSection>}
      {chosen.has('queue') && <FormalSection number={8} title="Workload & Standard Queue">
        <FormalTable label="Standard queue performance"><thead><tr><th>Measure</th><th>Value</th><th>Timing measure</th><th>Value</th></tr></thead><tbody>
          <tr><td>Queue entries in period</td><td>{report.queuePerformance.queueEntries}</td><td>Average queue wait</td><td>{formatDuration(report.queuePerformance.averageQueueWaitSeconds)}</td></tr>
          <tr><td>Current queue count</td><td>{report.queuePerformance.currentQueueCount}</td><td>Longest queue wait</td><td>{formatDuration(report.queuePerformance.longestQueueWaitSeconds)}</td></tr>
          <tr><td>Current Processing orders</td><td>{status.processing}</td><td>Average job duration</td><td>{formatDuration(report.queuePerformance.averageJobDurationSeconds)}</td></tr>
          <tr><td>Current Ready orders</td><td>{status.readyForClaiming}</td><td>Average confirmation-to-ready</td><td>{formatDuration(report.queuePerformance.averageConfirmationToReadySeconds)}</td></tr>
        </tbody></FormalTable><p>Standard queue figures exclude Tarpaulin production.</p>
      </FormalSection>}
      {chosen.has('tarpaulin') && <FormalSection number={9} title="Tarpaulin Production">
        <FormalTable label="Tarpaulin production"><thead><tr><th>Orders received</th><th>Completed</th><th>Pieces received</th><th>Area received</th></tr></thead><tbody>
          <tr><td>{report.tarpaulinProduction.ordersReceived}</td><td>{report.tarpaulinProduction.completedOrders}</td><td>{report.tarpaulinProduction.piecesReceived}</td><td>{quantity.format(report.tarpaulinProduction.squareFeetReceived)} sq ft</td></tr>
        </tbody></FormalTable>
      </FormalSection>}
      {chosen.has('observations') && <FormalSection number={10} title="Operational Observations">
        <ol className="staff-formal-findings">{observations(report).map(item => <li key={item}>{item}</li>)}</ol>
      </FormalSection>}
      {chosen.has('revenue') && <section className="staff-formal-appendix"><h2>Daily Sales</h2>
        <FormalTable label="Daily sales detail"><thead><tr><th>Date</th><th>Orders received</th><th>Successful payments</th><th>Collected revenue</th></tr></thead><tbody>
          {report.dailySales.map(row => <tr key={row.date}><td>{formatDate(row.date)}</td><td>{row.ordersReceived}</td><td>{financialCount(report, row.successfulPayments)}</td><td>{financial(report, row.collectedRevenue)}</td></tr>)}
        </tbody><tfoot><tr><th>Selected-period total</th><th>{report.kpis.ordersReceived}</th><th>{financialCount(report, report.kpis.successfulPaymentCount)}</th><th>{financial(report, report.kpis.collectedRevenue)}</th></tr></tfoot></FormalTable>
      </section>}
      {chosen.has('services') && <section className="staff-formal-appendix"><h2>Service Detail</h2>
        <FormalTable label="Service volume detail"><thead><tr><th>Service</th><th>Orders</th><th>Share</th><th>Completed</th><th>Received output</th></tr></thead><tbody>
          {report.servicePerformance.map(service => <tr key={service.serviceCode}><td>{service.serviceDisplayName}</td><td>{service.ordersReceived}</td><td>{service.percentageOfOrders.toFixed(2)}%</td><td>{service.completedOrders}</td><td>{service.outputQuantity === null ? 'Not available' : `${quantity.format(service.outputQuantity)} ${service.outputUnit}`}</td></tr>)}
        </tbody></FormalTable>
        <FormalTable label="Service revenue detail"><thead><tr><th>Service</th><th>Successful payments</th><th>Collected revenue</th><th>Average order value</th></tr></thead><tbody>
          {report.servicePerformance.map(service => <tr key={service.serviceCode}><td>{service.serviceDisplayName}</td><td>{financialCount(report, service.successfulPayments)}</td><td>{financial(report, service.collectedRevenue)}</td><td>{financial(report, service.averageOrderValue)}</td></tr>)}
        </tbody></FormalTable>
      </section>}
      {chosen.has('resources') && <section className="staff-formal-appendix"><h2>Inventory Movements</h2>
        {report.resourceUtilization.length ? <><FormalTable label="Inventory movement quantities" className="staff-inventory-movement-table"><thead><tr><th>Item / base unit</th><th>Restocked</th><th>Adjustment</th><th>System Adjustment</th><th>Transfer Dispatch</th><th>Transfer Receipt</th><th>Transfer Return</th><th>Consumption</th><th>Net movement</th></tr></thead><tbody>
          {report.resourceUtilization.map(item => <tr key={item.itemCode}><td>{item.itemDisplayName}<small>{item.baseUnit}</small></td><td>{quantity.format(item.manualRestock)}</td><td>{quantity.format(item.manualAdjustment)}</td><td>{quantity.format(item.systemAdjustment)}</td><td>{quantity.format(item.transferDispatch)}</td><td>{quantity.format(item.transferReceipt)}</td><td>{quantity.format(item.transferReturn)}</td><td>{quantity.format(item.automaticConsumption)}</td><td>{quantity.format(item.netMovement)}</td></tr>)}
        </tbody></FormalTable><FormalTable label="Inventory movement reporting detail"><thead><tr><th>Item</th><th>Reporting-unit consumption</th><th>Transaction count</th></tr></thead><tbody>
          {report.resourceUtilization.map(item => <tr key={item.itemCode}><td>{item.itemDisplayName}</td><td>{item.consumptionInReportingUnit === null ? 'Not configured' : `${quantity.format(item.consumptionInReportingUnit)} ${item.reportingUnit}`}</td><td>{item.transactionCount}</td></tr>)}
        </tbody></FormalTable></> : <p>No inventory movements were recorded during the selected period.</p>}
      </section>}
      {chosen.has('inventory') && <section className="staff-formal-appendix"><h2>Inventory Status Detail</h2>
        <p>Current snapshot at report generation; not limited to the selected period.</p>
        <FormalTable label="Inventory status detail"><thead><tr><th>Item</th><th>Unit</th><th>On hand</th><th>Minimum</th><th>Status</th></tr></thead><tbody>
          {report.inventoryStatus.map(item => <tr key={item.itemCode}><td>{item.itemDisplayName}</td><td>{item.baseUnit}{item.reportingUnit ? ` / ${item.reportingUnit}` : ''}</td><td>{quantity.format(item.quantityOnHand)}</td><td>{quantity.format(item.minimumThreshold)}</td><td>{stockLabel(item.stockStatus)}</td></tr>)}
        </tbody></FormalTable>
      </section>}
      <footer className="staff-formal-notes"><p><strong>Internal management report; not an accounting financial statement.</strong></p></footer>
    </article>
  </div></main>
}

function CategoryPrintReport({ shopName, report, preparedBy, documentTitle, returnUrl, categories }: {
  shopName: string; report: BranchAdminReport; preparedBy: string; documentTitle: string; returnUrl: string
  categories: Extract<ReportCategorySelection, { mode: 'selected' }>['categories']
}) {
  const chosen = new Set(categories)
  const analysis = selectedReportAnalysis(categories, report, amount => financial(report, amount))
  return <main className="staff-report-print px-4 py-8 sm:px-6"><div className="mx-auto max-w-5xl">
    <PrintReportControl returnUrl={returnUrl} title={documentTitle} />
    <article className="staff-report-document staff-formal-report">
      <header className="staff-formal-cover"><p className="staff-formal-brand">{shopName}</p>
        <h1>Selected Branch Report Categories</h1><p className="staff-formal-classification">Internal Management Report</p>
        <dl className="staff-formal-metadata"><div><dt>Branch</dt><dd>{report.report.branchName}</dd></div>
          <div><dt>Branch address</dt><dd>{report.report.branchAddress}</dd></div>
          <div><dt>Reporting period</dt><dd>{formatDate(report.report.startDate)} – {formatDate(report.report.endDate)}</dd></div>
          <div><dt>Generated</dt><dd>{reportDateTime.format(new Date(report.report.generatedAt))} (Asia/Manila)</dd></div>
          <div><dt>Prepared by</dt><dd>{preparedBy}</dd></div></dl></header>

      <section className="staff-formal-summary" aria-label="Executive Summary"><h2>EXECUTIVE SUMMARY</h2><p>{analysis.summary}</p></section>
      <FormalSection number={1} title="INTRODUCTION AND REPORT PURPOSE"><p>{analysis.introduction}</p></FormalSection>
      <FormalSection number={2} title="KEY FINDINGS AND MANAGEMENT ANALYSIS">
        <ul className="staff-formal-findings">{analysis.findings.map((finding, index) => <li key={index}>{finding}</li>)}</ul>
      </FormalSection>
      {reportCategories.filter(category => category.id !== 'full' && chosen.has(category.id)).map((category, index) =>
        <FormalSection key={category.id} number={index + 3} title={category.title}>
          {category.id === 'registered-sales' || category.id === 'walk-in-sales' ? <>
            <p>Selected-period summary from validated order and successful-payment totals. No transaction detail is included.</p>
            <FormalTable label={`${category.title} summary`}><thead><tr><th>Orders received</th><th>Collected revenue</th></tr></thead><tbody><tr>
              <td>{category.id === 'registered-sales' ? report.kpis.registeredOrders : report.kpis.walkInOrders}</td>
              <td>{financial(report, category.id === 'registered-sales' ? report.revenuePayments.byOrderType.registered : report.revenuePayments.byOrderType.walkIn)}</td>
            </tr></tbody></FormalTable></> : null}
          {category.id === 'branch-performance' ? <FormalTable label="Branch performance summary"><thead><tr><th>Branch</th><th>Orders received</th><th>Completed orders</th><th>Collected revenue</th></tr></thead><tbody><tr>
            <td>{report.report.branchName}</td><td>{report.kpis.ordersReceived}</td><td>{report.kpis.completedOrders}</td><td>{financial(report, report.kpis.collectedRevenue)}</td>
          </tr></tbody></FormalTable> : null}
          {category.id === 'service' ? <FormalTable label="Service performance"><thead><tr><th>Service</th><th>Orders received</th><th>Completed</th><th>Collected revenue</th></tr></thead><tbody>{report.servicePerformance.map(row =>
            <tr key={row.serviceCode}><td>{row.serviceDisplayName}</td><td>{row.ordersReceived}</td><td>{row.completedOrders}</td><td>{financial(report, row.collectedRevenue)}</td></tr>)}</tbody></FormalTable> : null}
          {category.id === 'inventory-status' ? <><p>Current snapshot at report generation; not limited to the selected period.</p><FormalTable label="Inventory status"><thead><tr><th>Item</th><th>On hand</th><th>Minimum</th><th>Status</th></tr></thead><tbody>{report.inventoryStatus.map(row =>
            <tr key={row.itemCode}><td>{row.itemDisplayName}</td><td>{quantity.format(row.quantityOnHand)} {row.baseUnit}</td><td>{quantity.format(row.minimumThreshold)} {row.baseUnit}</td><td>{stockLabel(row.stockStatus)}</td></tr>)}</tbody></FormalTable></> : null}
          {category.id === 'inventory-movement' ? <FormalTable label="Inventory movement" className="staff-inventory-movement-table"><thead><tr><th>Item</th><th>Restock</th><th>Adjustment</th><th>System Adjustment</th><th>Transfer Dispatch</th><th>Transfer Receipt</th><th>Transfer Return</th><th>Consumption</th><th>Net movement</th></tr></thead><tbody>{report.resourceUtilization.map(row =>
            <tr key={row.itemCode}><td>{row.itemDisplayName} ({row.baseUnit})</td><td>{quantity.format(row.manualRestock)}</td><td>{quantity.format(row.manualAdjustment)}</td><td>{quantity.format(row.systemAdjustment)}</td><td>{quantity.format(row.transferDispatch)}</td><td>{quantity.format(row.transferReceipt)}</td><td>{quantity.format(row.transferReturn)}</td><td>{quantity.format(row.automaticConsumption)}</td><td>{quantity.format(row.netMovement)}</td></tr>)}</tbody></FormalTable> : null}
          {category.id === 'tarpaulin-production' ? <FormalTable label="Tarpaulin production"><thead><tr><th>Orders received</th><th>Completed orders</th><th>Pieces received</th><th>Square feet received</th></tr></thead><tbody><tr>
            <td>{report.tarpaulinProduction.ordersReceived}</td><td>{report.tarpaulinProduction.completedOrders}</td><td>{quantity.format(report.tarpaulinProduction.piecesReceived)}</td><td>{quantity.format(report.tarpaulinProduction.squareFeetReceived)}</td>
          </tr></tbody></FormalTable> : null}
        </FormalSection>)}
    </article>
  </div></main>
}

export async function BranchReportView({ searchParams, printMode = false }: { searchParams: SearchParams; printMode?: boolean }) {
  const { shop_name: shopName } = await getPublicShopBranding()
  const params = await searchParams
  const categoryRequest = printMode && params.mode === 'categories'
  const categories = categoryRequest && params.category !== undefined && params.section === undefined
    ? parseReportCategories(params.category) : { mode: 'invalid' as const }
  const selection = printMode && !categoryRequest && params.category === undefined
    ? parseReportSelection(params.mode, params.section) : !printMode ? { mode: 'full' as const } : { mode: 'invalid' as const }
  if ((categoryRequest ? categories.mode : selection.mode) === 'invalid') return <main className="mx-auto max-w-2xl px-4 py-10">
    <h1 className="text-2xl font-bold text-[#19285f]">Invalid report selection</h1>
    <p className="mt-3 text-slate-700">Choose a valid report category or section from the Reports page and try again.</p>
    <Link href="/staff/reports" className="mt-5 inline-block font-semibold text-teal-700 underline">Back to Reports</Link>
  </main>
  const periodInput = { period: params.period, from: params.from, to: params.to }
  const period = printMode ? parsePrintableReportPeriod(periodInput) : normalizeReportPeriod(periodInput)
  if (!period) return <main className="mx-auto max-w-2xl px-4 py-10" role="alert">
    <h1 className="text-2xl font-bold text-[#19285f]">Report unavailable</h1>
    <p className="mt-3 text-slate-700">The reporting period is invalid. Return to Reports and choose a valid period before printing.</p>
    <Link href="/staff/reports" className="mt-5 inline-block font-semibold text-teal-700 underline">Back to Reports</Link>
  </main>
  const [context, report] = await Promise.all([getBranchAdminContext(), getBranchAdminReport(period)])
  const mostFrequent = [...report.servicePerformance].sort((a, b) => b.ordersReceived - a.ordersReceived)[0]
  const customerPhrase = `${report.kpis.uniqueRegisteredCustomers} registered customer${report.kpis.uniqueRegisteredCustomers === 1 ? '' : 's'} and ${report.kpis.walkInCustomerVisits} Walk-In customer visit${report.kpis.walkInCustomerVisits === 1 ? '' : 's'}`
  const periodLinks = [
    ['day', 'Current Day'], ['week', 'Current Week'], ['month', 'Current Calendar Month'],
  ] as const
  const status = report.orderOperations.currentStatusCounts
  const printUrl = `/staff/reports/print?period=custom&from=${period.startDate}&to=${period.endDate}`
  const reportsUrl = `/staff/reports?period=custom&from=${period.startDate}&to=${period.endDate}`
  const documentTitle = `SwiftPress - ${report.report.branchName} - Branch Performance Report - ${period.startDate} to ${period.endDate}`
  const periodLabel = period.mode === 'day' ? 'Current Day' : period.mode === 'week' ? 'Current Week' : period.mode === 'month' ? 'Current Calendar Month' : 'Custom Range'
  const reportingPeriod = period.startDate === period.endDate ? formatDate(period.startDate) : `${formatDate(period.startDate)} – ${formatDate(period.endDate)}`
  const orderTypeTotal = report.kpis.registeredOrders + report.kpis.walkInOrders
  const registeredOrderShare = orderTypeTotal === 0 ? 0 : (report.kpis.registeredOrders / orderTypeTotal) * 100
  const customerActivityMaximum = Math.max(1, report.kpis.uniqueRegisteredCustomers, report.kpis.walkInCustomerVisits)
  const paymentMethodRevenueTotal = report.revenuePayments.byPaymentMethod.cash + report.revenuePayments.byPaymentMethod.gcashCounter + report.revenuePayments.byPaymentMethod.gcashOnline
  const orderTypeRevenueTotal = report.revenuePayments.byOrderType.registered + report.revenuePayments.byOrderType.walkIn
  const inventorySummary = {
    total: report.inventoryStatus.length,
    lowStock: report.inventoryStatus.filter((item) => item.stockStatus === 'low_stock').length,
    outOfStock: report.inventoryStatus.filter((item) => item.stockStatus === 'out_of_stock').length,
  }

  if (categoryRequest && categories.mode === 'selected') return <CategoryPrintReport shopName={shopName} report={report}
    preparedBy={context.displayName} documentTitle={`${documentTitle} - Selected Categories`} returnUrl={reportsUrl} categories={categories.categories} />
  if (printMode && selection.mode === 'selected') return <SelectivePrintReport shopName={shopName} report={report}
    preparedBy={context.displayName} documentTitle={`${documentTitle} - Selected Sections`} returnUrl={reportsUrl} sections={selection.sections} />
  if (printMode) return <FormalPrintReport shopName={shopName} report={report} preparedBy={context.displayName} documentTitle={documentTitle} returnUrl={reportsUrl} />

  return <main className="px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto max-w-[90rem]">
    <header><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Reports</h1><p className="mt-2 text-slate-600">Monitor branch performance, operations, revenue, customers, and resources.</p></header>
    <section aria-label="Reporting period controls" className="mt-7">
      <div className="flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
        <div className="flex flex-wrap gap-2">{periodLinks.map(([mode, label]) => <Link key={mode} href={`/staff/reports?period=${mode}`} aria-current={period.mode === mode ? 'page' : undefined} className={`inline-flex min-h-11 items-center rounded-lg border px-4 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${period.mode === mode ? 'border-teal-400 bg-teal-50 text-teal-800' : 'border-slate-300 bg-white text-[#19285f] hover:border-teal-300 hover:bg-teal-50/70 hover:text-teal-800'}`}>{label}</Link>)}<CustomRangePanel active={period.mode === 'custom'} href={`/staff/reports?period=custom&from=${period.startDate}&to=${period.endDate}`} triggerClassName={`inline-flex min-h-11 items-center rounded-lg border px-4 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${period.mode === 'custom' ? 'border-teal-400 bg-teal-50 text-teal-800' : 'border-slate-300 bg-white text-[#19285f] hover:border-teal-300 hover:bg-teal-50/70 hover:text-teal-800'}`}><Form action="/staff/reports" className="grid gap-3 sm:grid-cols-2 lg:grid-cols-[11rem_11rem_auto] lg:items-end">
          <input type="hidden" name="period" value="custom" />
          <label className="flex min-w-0 flex-col gap-1 text-sm font-semibold text-slate-700">From<input required type="date" name="from" defaultValue={period.startDate} className="min-h-11 w-full min-w-0 rounded-lg border border-slate-300 bg-white px-3 outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-200" /></label>
          <label className="flex min-w-0 flex-col gap-1 text-sm font-semibold text-slate-700">To<input required type="date" name="to" defaultValue={period.endDate} className="min-h-11 w-full min-w-0 rounded-lg border border-slate-300 bg-white px-3 outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-200" /></label>
          <button type="submit" className="min-h-11 rounded-lg bg-[#315fdc] px-4 text-sm font-bold text-white outline-none transition hover:bg-[#2449b5] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 sm:col-span-2 lg:col-span-1">Apply range</button>
        </Form></CustomRangePanel></div>
        <Link href={printUrl} target="_blank" rel="noopener" className="inline-flex min-h-11 items-center justify-center gap-2 self-start rounded-lg border border-teal-700 bg-teal-700 px-4 text-sm font-semibold !text-white shadow-sm outline-none transition-colors hover:border-teal-800 hover:bg-teal-800 hover:!text-white focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-[18px] fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 3v12m0 0 4-4m-4 4-4-4"/><path d="M5 20h14"/></svg>Export PDF</Link>
      </div>
      {period.customRangeInvalid ? <p role="alert" className="mt-4 rounded-lg border border-amber-300 bg-amber-50 px-4 py-3 text-sm font-semibold text-amber-900">The custom date range was invalid. Showing the current calendar month instead.</p> : null}
    </section>
    <SelectiveExportControl from={period.startDate} to={period.endDate} />

    <section aria-labelledby="report-overview-heading" className="mt-5 rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
      <p className="text-xs font-bold uppercase tracking-[0.14em] text-teal-700">Report Overview</p>
      <div className="mt-1 flex flex-wrap items-center gap-2.5">
        <h2 id="report-overview-heading" className="text-2xl font-extrabold tracking-tight text-[#19285f]">{reportingPeriod}</h2>
        <span className="inline-flex rounded-full border border-emerald-200 bg-emerald-50 px-2.5 py-1 text-xs font-bold text-emerald-800">{periodLabel}</span>
      </div>
      <p className="mt-1.5 text-sm text-slate-500">Summary of your branch&apos;s performance for the selected period.</p>

      <div aria-label="Selected-period report highlights" className="mt-6 grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        {[
          { label: 'Orders Received', value: report.kpis.ordersReceived, accent: 'bg-blue-50 text-blue-700', icon: <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><rect x="5" y="3" width="14" height="18" rx="2"/><path d="M9 8h6M9 12h6M9 16h4"/></svg> },
          { label: 'Completed Orders', value: report.kpis.completedOrders, accent: 'bg-emerald-50 text-emerald-700', icon: <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="m8 12 2.5 2.5L16 9"/></svg> },
          { label: collectionLabel(report.financialReconciliation), value: financial(report, report.kpis.collectedRevenue), accent: 'bg-teal-50 text-teal-700', icon: <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M9 7v10M9 7h4a3 3 0 0 1 0 6H9M7 10h7"/></svg> },
          { label: 'Total Customers Served', value: report.kpis.totalCustomersServed, accent: 'bg-cyan-50 text-cyan-700', icon: <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="9" cy="8" r="3"/><path d="M3.5 19a5.5 5.5 0 0 1 11 0M16 4.5a3 3 0 0 1 0 5.8M16.5 14a5 5 0 0 1 4 5"/></svg> },
        ].map((item) => <div key={item.label} className="flex items-center gap-3 rounded-xl border border-slate-200 bg-slate-50/70 p-4"><span className={`grid size-10 shrink-0 place-items-center rounded-lg ${item.accent}`}>{item.icon}</span><div className="min-w-0"><p className="text-sm font-semibold text-slate-600">{item.label}</p><p className="mt-1 break-words text-2xl font-extrabold tabular-nums text-[#1f3177]">{item.value}</p></div></div>)}
      </div>

      <dl className="mt-6 grid gap-x-6 gap-y-5 border-t border-slate-200 pt-6 sm:grid-cols-2 xl:grid-cols-3">
        {[
          ['Branch', report.report.branchName],
          ['Branch address', report.report.branchAddress],
          ['Reporting Period', `${reportingPeriod} (Asia/Manila)`],
          ['Generated', `${reportDateTime.format(new Date(report.report.generatedAt))} (Asia/Manila)`],
          ['Prepared by', context.displayName],
          ['Currency', 'Philippine Peso (PHP)'],
        ].map(([label, value]) => <div key={label} className="min-w-0"><dt className="text-xs font-bold uppercase tracking-wide text-slate-400">{label}</dt><dd className="mt-1 break-words text-base font-semibold text-[#19285f]">{value}</dd></div>)}
      </dl>

      <details open className="group mt-6 overflow-hidden rounded-xl border border-teal-200 bg-white/80">
        <summary className="flex cursor-pointer list-none items-center justify-between gap-4 bg-teal-50/80 px-4 py-4 outline-none transition-colors hover:bg-teal-100/70 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-teal-700 [&::-webkit-details-marker]:hidden sm:px-5">
          <span className="flex min-w-0 items-center gap-3">
            <span aria-hidden="true" className="grid size-10 shrink-0 place-items-center rounded-lg bg-teal-50 text-teal-700"><svg viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M6 3h9l3 3v15H6z"/><path d="M15 3v4h4M9 12h6M9 16h4"/></svg></span>
            <span className="min-w-0"><span className="block font-extrabold text-[#19285f]">Executive Summary</span><span className="mt-0.5 block text-sm text-slate-500">Key observations for the selected reporting period.</span></span>
          </span>
          <span aria-hidden="true" className="shrink-0 text-teal-700"><svg viewBox="0 0 20 20" className="hidden size-5 fill-none stroke-current stroke-2 group-open:block" strokeLinecap="round" strokeLinejoin="round"><path d="m5 12 5-5 5 5"/></svg><svg viewBox="0 0 20 20" className="size-5 fill-none stroke-current stroke-2 group-open:hidden" strokeLinecap="round" strokeLinejoin="round"><path d="m5 8 5 5 5-5"/></svg></span>
        </summary>
        <div className="border-t border-teal-200 bg-teal-50/20 px-4 py-4 sm:px-5">
          <p className="leading-7 text-slate-800">For the selected reporting period, {report.report.branchName} received <strong>{report.kpis.ordersReceived}</strong> orders and completed <strong>{report.kpis.completedOrders}</strong> orders, with collected revenue of <strong>{financial(report, report.kpis.collectedRevenue)}</strong>. {mostFrequent && mostFrequent.ordersReceived > 0 ? `${mostFrequent.serviceDisplayName} was the most frequently ordered service. ` : 'No service orders were received. '}The branch served {customerPhrase}. As of report generation, {report.kpis.lowStockItems} inventory item{report.kpis.lowStockItems === 1 ? ' is' : 's are'} at or below the minimum stock threshold.</p>
        </div>
      </details>
    </section>

    <div className="staff-report-document">
    <nav aria-label="Report sections" className="sticky top-[4.5rem] z-10 mt-6 rounded-xl border border-slate-200 bg-white/95 backdrop-blur-sm">
      <div className="overflow-x-auto">
        <div className="flex min-w-max px-2">
          {[
            ['Overview', 1], ['Orders', 2], ['Customers', 3], ['Revenue', 4], ['Services', 5],
            ['Resources', 6], ['Inventory', 7], ['Workload', 8], ['Tarpaulin', 9], ['Observations', 10],
          ].map(([label, number]) => <a key={label} href={`#report-section-${number}`} data-report-section={number} className="staff-report-section-link relative inline-flex min-h-12 cursor-pointer items-center gap-2 whitespace-nowrap rounded-lg px-3 text-sm font-medium text-slate-600 outline-none transition-colors after:absolute after:inset-x-3 after:bottom-0 after:h-0.5 after:bg-current after:opacity-0 hover:bg-teal-50/70 hover:text-teal-700 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-inset"><ReportSectionIcon number={Number(number)} />{label}</a>)}
        </div>
      </div>
    </nav>
    <style>{`
      .staff-report-document:not(:has(.staff-report-section:target)) .staff-report-section-link[data-report-section='1'],
      .staff-report-document:has(#report-section-1:target) .staff-report-section-link[data-report-section='1'],
      .staff-report-document:has(#report-section-2:target) .staff-report-section-link[data-report-section='2'],
      .staff-report-document:has(#report-section-3:target) .staff-report-section-link[data-report-section='3'],
      .staff-report-document:has(#report-section-4:target) .staff-report-section-link[data-report-section='4'],
      .staff-report-document:has(#report-section-5:target) .staff-report-section-link[data-report-section='5'],
      .staff-report-document:has(#report-section-6:target) .staff-report-section-link[data-report-section='6'],
      .staff-report-document:has(#report-section-7:target) .staff-report-section-link[data-report-section='7'],
      .staff-report-document:has(#report-section-8:target) .staff-report-section-link[data-report-section='8'],
      .staff-report-document:has(#report-section-9:target) .staff-report-section-link[data-report-section='9'],
      .staff-report-document:has(#report-section-10:target) .staff-report-section-link[data-report-section='10'] {
        color: var(--color-teal-600);
        font-weight: 600;
      }

      .staff-report-document:not(:has(.staff-report-section:target)) .staff-report-section-link[data-report-section='1']::after,
      .staff-report-document:has(#report-section-1:target) .staff-report-section-link[data-report-section='1']::after,
      .staff-report-document:has(#report-section-2:target) .staff-report-section-link[data-report-section='2']::after,
      .staff-report-document:has(#report-section-3:target) .staff-report-section-link[data-report-section='3']::after,
      .staff-report-document:has(#report-section-4:target) .staff-report-section-link[data-report-section='4']::after,
      .staff-report-document:has(#report-section-5:target) .staff-report-section-link[data-report-section='5']::after,
      .staff-report-document:has(#report-section-6:target) .staff-report-section-link[data-report-section='6']::after,
      .staff-report-document:has(#report-section-7:target) .staff-report-section-link[data-report-section='7']::after,
      .staff-report-document:has(#report-section-8:target) .staff-report-section-link[data-report-section='8']::after,
      .staff-report-document:has(#report-section-9:target) .staff-report-section-link[data-report-section='9']::after,
      .staff-report-document:has(#report-section-10:target) .staff-report-section-link[data-report-section='10']::after {
        opacity: 1;
      }
    `}</style>

    <Section number={1} title="Key Performance Indicators" subtitle="Selected-period activity and current branch snapshot." compact>
      <div className="flex flex-col gap-4">
      <div className="grid items-stretch gap-3 xl:h-[188px] xl:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_minmax(320px,0.95fr)]">
        <section aria-labelledby="orders-received-analytics-heading" className="flex min-w-0 flex-col overflow-hidden rounded-xl border border-slate-200 bg-white p-4">
          <div><p className="text-sm font-semibold text-slate-600">Orders Received</p><h3 id="orders-received-analytics-heading" className="mt-1 text-3xl font-extrabold tabular-nums text-[#1f3177]">{report.kpis.ordersReceived}</h3></div>
          <div className="mt-2 min-h-0 flex-1"><DailyTrendChart kind="orders" points={report.dailySales.map((row) => ({ date: row.date, value: row.ordersReceived }))} /></div>
        </section>

        <section aria-labelledby="revenue-analytics-heading" className="flex min-w-0 flex-col overflow-hidden rounded-xl border border-slate-200 bg-white p-4">
          <div className="min-w-0"><p className="text-sm font-semibold text-slate-600">Collected Revenue</p><h3 id="revenue-analytics-heading" className="mt-1 break-words text-3xl font-extrabold tabular-nums text-[#1f3177]">{financial(report, report.kpis.collectedRevenue)}</h3></div>
          <div className="mt-2 min-h-0 flex-1"><DailyTrendChart kind="revenue" points={report.dailySales.map((row) => ({ date: row.date, value: row.collectedRevenue }))} /></div>
        </section>

        <section aria-labelledby="supporting-kpis-heading" className="h-full min-h-0 min-w-0 overflow-hidden">
          <h3 id="supporting-kpis-heading" className="sr-only">Supporting selected-period KPIs</h3>
          <div className="grid h-full gap-2.5 sm:grid-cols-2 xl:grid-cols-2 xl:grid-rows-2">
            {[
              { label: 'Completed Orders', value: report.kpis.completedOrders, color: 'bg-emerald-50 text-emerald-700', icon: <><circle cx="12" cy="12" r="9"/><path d="m8 12 2.5 2.5L16 9"/></> },
              { label: 'Successful Payments', value: financialCount(report, report.kpis.successfulPaymentCount), color: 'bg-teal-50 text-teal-700', icon: <><rect x="3" y="6" width="18" height="13" rx="2"/><path d="M3 10h18M7 15h3"/></> },
              { label: 'Average Order Value', value: financial(report, report.kpis.averageOrderValue), color: 'bg-blue-50 text-blue-700', icon: <><circle cx="12" cy="12" r="9"/><path d="M9 7v10M9 7h4a3 3 0 0 1 0 6H9M7 10h7"/></> },
              { label: 'Released Orders', value: report.kpis.releasedOrders, color: 'bg-violet-50 text-violet-700', icon: <><path d="M4 13h16l-2 8H6l-2-8Z"/><path d="M8 13V8a4 4 0 0 1 8 0v5M9 17l2 2 4-4"/></> },
            ].map((item) => <div key={item.label} className="flex min-h-0 flex-col justify-between overflow-hidden rounded-xl border border-slate-200 bg-white p-3"><div className="flex items-start justify-between gap-2"><p className="text-sm font-semibold leading-5 text-slate-600">{item.label}</p><span aria-hidden="true" className={`grid size-8 shrink-0 place-items-center rounded-full ${item.color}`}><svg viewBox="0 0 24 24" className="size-4 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round">{item.icon}</svg></span></div><p className="mt-1.5 break-words text-2xl font-extrabold tabular-nums text-[#1f3177]">{item.value}</p></div>)}
          </div>
        </section>
      </div>

      <div className="grid items-stretch gap-3 xl:min-h-32 xl:grid-cols-[0.9fr_0.9fr_1.2fr]">
        <section aria-labelledby="order-type-heading" className="overflow-hidden rounded-xl border border-slate-200 bg-white p-4 xl:p-3.5">
          <h3 id="order-type-heading" className="font-bold text-[#19285f]">Order Type <span className="font-medium text-slate-500">(Orders Received)</span></h3>
          <dl className="mt-3 space-y-2.5">{[
            { label: 'Registered Orders', value: report.kpis.registeredOrders, width: registeredOrderShare, track: 'bg-blue-50', color: 'bg-blue-500' },
            { label: 'Walk-In Orders', value: report.kpis.walkInOrders, width: orderTypeTotal === 0 ? 0 : 100 - registeredOrderShare, track: 'bg-teal-50', color: 'bg-teal-600' },
          ].map((item) => <div key={item.label} className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-x-2.5 gap-y-1.5 sm:grid-cols-[minmax(0,1fr)_1.75rem_minmax(5.625rem,0.75fr)]"><dt className="text-sm font-semibold text-slate-600 xl:text-[13px]">{item.label}</dt><dd className="text-right font-extrabold tabular-nums text-[#1f3177]">{item.value}</dd><div className={`col-span-2 h-2 w-full overflow-hidden rounded-full sm:col-span-1 ${item.track}`}><div className={`h-full rounded-full ${item.color}`} style={{ width: `${item.width}%` }}/></div></div>)}</dl>
        </section>

        <section aria-labelledby="customer-activity-heading" className="overflow-hidden rounded-xl border border-slate-200 bg-white p-4 xl:p-3.5">
          <h3 id="customer-activity-heading" className="font-bold text-[#19285f]">Customer Activity</h3>
          <div className="mt-3 space-y-2.5">{[
            { label: 'Unique Registered Customers', value: report.kpis.uniqueRegisteredCustomers, color: 'bg-teal-600' },
            { label: 'Walk-In Customer Visits', value: report.kpis.walkInCustomerVisits, color: 'bg-blue-500' },
          ].map((item) => <div key={item.label} className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-x-2.5 gap-y-1.5 sm:grid-cols-[minmax(0,1fr)_1.75rem_minmax(5.625rem,0.75fr)]"><p className="text-sm font-semibold text-slate-600 xl:text-[13px]">{item.label}</p><p className="text-right font-extrabold tabular-nums text-[#1f3177]">{item.value}</p><div className="col-span-2 h-2 w-full overflow-hidden rounded-full bg-slate-100 sm:col-span-1"><div className={`h-full rounded-full ${item.color}`} style={{ width: `${(item.value / customerActivityMaximum) * 100}%` }}/></div></div>)}</div>
        </section>

        <section aria-labelledby="snapshot-kpis-heading" className="overflow-hidden rounded-xl border border-teal-200 bg-teal-50/70 p-4 xl:p-3">
          <h3 id="snapshot-kpis-heading" className="font-bold text-teal-800">Current snapshot <span className="font-medium text-slate-500">(as of report generation)</span></h3>
          <div className="mt-3 grid gap-3 sm:grid-cols-3 xl:mt-2 xl:grid-cols-3 xl:gap-2">{[
            { label: 'Active Orders', value: report.kpis.activeOrders, note: 'Current branch state' },
            { label: 'Current Standard Queue', value: report.kpis.currentQueueCount, note: 'Tarpaulin excluded' },
            { label: 'Low-Stock Items', value: report.kpis.lowStockItems, note: 'At or below threshold' },
          ].map((item) => <div key={item.label} className="min-w-0 rounded-xl border border-teal-100 bg-white/90 p-2.5 xl:p-2"><p className="text-xs font-semibold leading-4 text-slate-600 xl:text-[11px] xl:leading-3">{item.label}</p><p className="mt-1 text-2xl font-extrabold tabular-nums leading-none text-[#1f3177] xl:text-xl">{item.value}</p><p className="mt-1 text-xs leading-4 text-slate-500 xl:text-[11px] xl:leading-3">{item.note}</p></div>)}</div>
        </section>
      </div>
      </div>
    </Section>

    <Section number={2} title="Order Operations">
      <div className="grid items-stretch gap-4 lg:grid-cols-2">
        <section aria-labelledby="current-status-snapshot-heading" className="flex min-w-0 flex-col">
          <h3 id="current-status-snapshot-heading" className="font-bold text-slate-800">Current status snapshot</h3>
          <dl className="mt-3 flex-1 divide-y divide-slate-200 overflow-hidden rounded-xl border border-slate-200">{[
            ['Pending', status.pending, 'bg-amber-500'],
            ['Confirmed', status.confirmed, 'bg-blue-500'],
            ['Processing', status.processing, 'bg-violet-500'],
            ['Ready for Claiming', status.readyForClaiming, 'bg-teal-500'],
            ['Completed', status.completed, 'bg-slate-400'],
          ].map(([label, value, color]) => <div key={label} className="flex min-h-12 items-center justify-between gap-4 px-4 py-2.5"><dt className="flex min-w-0 items-center gap-3"><span aria-hidden="true" className={`size-2.5 shrink-0 rounded-full ${color}`} /><span>{label}</span></dt><dd className="shrink-0 font-bold tabular-nums text-[#1f3177]">{value}</dd></div>)}</dl>
        </section>

        <section aria-labelledby="selected-period-activity-heading" className="flex min-w-0 flex-col">
          <h3 id="selected-period-activity-heading" className="font-bold text-slate-800">Selected-period activity</h3>
          <dl className="mt-3 flex-1 divide-y divide-slate-200 overflow-hidden rounded-xl border border-slate-200">{[
            ['Orders Received', report.kpis.ordersReceived],
            ['Orders Confirmed', report.kpis.confirmedOrders],
            ['Orders Completed', report.kpis.completedOrders],
            ['Registered Orders', report.kpis.registeredOrders],
            ['Walk-In Orders', report.kpis.walkInOrders],
          ].map(([label, value]) => <div key={label} className="flex min-h-12 items-center justify-between gap-4 px-4 py-2.5"><dt className="min-w-0">{label}</dt><dd className="shrink-0 font-bold tabular-nums text-[#1f3177]">{value}</dd></div>)}</dl>
        </section>
      </div>

      <aside aria-labelledby="peak-ordering-hour-heading" className="mt-4 flex items-start gap-3 rounded-xl border border-blue-100 bg-blue-50/70 px-4 py-3.5">
        <span aria-hidden="true" className="grid size-9 shrink-0 place-items-center rounded-full bg-white text-blue-700"><svg viewBox="0 0 24 24" className="size-[18px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg></span>
        <div className="min-w-0"><h3 id="peak-ordering-hour-heading" className="text-sm font-semibold text-slate-600">Peak Ordering Hour</h3><p className="mt-0.5 font-bold text-[#19285f]">{peakHour(report.orderOperations.peakOrderingHour)}</p></div>
      </aside>
    </Section>

    <Section number={3} title="Customer Activity">
      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
        {[
          { label: 'Total Customers Served', value: report.customerActivity.totalCustomersServed, note: 'Selected-period activity', accent: 'bg-blue-50 text-blue-700', icon: <><circle cx="9" cy="8" r="3"/><path d="M3.5 19a5.5 5.5 0 0 1 11 0M16 4.5a3 3 0 0 1 0 5.8M16.5 14a5 5 0 0 1 4 5"/></> },
          { label: 'Unique Registered Customers', value: report.customerActivity.uniqueRegisteredCustomers, note: 'Unique customers', accent: 'bg-teal-50 text-teal-700', icon: <><circle cx="12" cy="8" r="3.5"/><path d="M5.5 20a6.5 6.5 0 0 1 13 0"/></> },
          { label: 'Walk-In Customer Visits', value: report.customerActivity.walkInCustomerVisits, note: 'Order/session visits', accent: 'bg-cyan-50 text-cyan-700', icon: <><path d="M5 21V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v16M9 21v-4h6v4M9 8h.01M15 8h.01M9 12h.01M15 12h.01"/></> },
        ].map((item) => <article key={item.label} className="flex min-h-32 items-center gap-4 rounded-xl border border-slate-200 bg-white p-4">
          <span aria-hidden="true" className={`grid size-11 shrink-0 place-items-center rounded-xl ${item.accent}`}><svg viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round">{item.icon}</svg></span>
          <div className="min-w-0"><h3 className="text-sm font-semibold text-slate-600">{item.label}</h3><p className="mt-1 text-3xl font-extrabold tabular-nums text-[#1f3177]">{item.value}</p><p className="mt-1 text-xs text-slate-500">{item.note}</p></div>
        </article>)}
      </div>

      <aside aria-labelledby="customer-counting-heading" className="mt-4 flex items-start gap-3 rounded-xl border border-blue-100 bg-blue-50/60 px-4 py-3.5">
        <span aria-hidden="true" className="grid size-8 shrink-0 place-items-center rounded-full bg-white text-blue-700"><svg viewBox="0 0 24 24" className="size-[17px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg></span>
        <div className="min-w-0"><h3 id="customer-counting-heading" className="text-sm font-bold text-[#19285f]">Customer counting</h3><p className="mt-0.5 text-sm leading-6 text-slate-600">Registered Customers represents unique registered customers. Walk-In visits are order/session visits, not counts of unique physical people.</p></div>
      </aside>
    </Section>

    <Section number={4} title="Revenue & Payments">
      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
        {[
          ['Total Collected Revenue', financial(report, report.revenuePayments.collectedRevenue)],
          ['Successful Payments', financialCount(report, report.revenuePayments.successfulPaymentCount)],
          ['Average Order Value', financial(report, report.revenuePayments.averageOrderValue)],
        ].map(([label, value]) => <article key={label} className="rounded-xl border border-slate-200 bg-slate-50/70 p-4"><h3 className="text-sm font-semibold text-[#19285f]">{label}</h3><p className="mt-2 break-words text-3xl font-extrabold tabular-nums text-[#1f3177]">{value}</p></article>)}
      </div>

      {report.financialReconciliation ? <div className="mt-4 grid items-stretch gap-4 lg:grid-cols-2">
        <section aria-labelledby="payment-method-revenue-heading" className="rounded-xl border border-slate-200 bg-white p-4">
          <h3 id="payment-method-revenue-heading" className="font-bold text-[#19285f]">Revenue by payment method</h3>
          <div className="mt-4 space-y-4">{[
            ['Cash', report.revenuePayments.byPaymentMethod.cash, 'bg-blue-500'],
            ['Counter GCash', report.revenuePayments.byPaymentMethod.gcashCounter, 'bg-teal-500'],
            ['Online GCash', report.revenuePayments.byPaymentMethod.gcashOnline, 'bg-cyan-500'],
          ].map(([label, rawValue, color]) => { const value = Number(rawValue); const percentage = paymentMethodRevenueTotal === 0 ? 0 : (value / paymentMethodRevenueTotal) * 100; return <div key={label}><div className="flex items-center justify-between gap-4 text-sm"><p className="font-semibold text-slate-600">{label}</p><p className="font-bold tabular-nums text-[#1f3177]">{financial(report, value)}</p></div><div className="mt-1.5 flex items-center gap-3"><div className="h-2 flex-1 overflow-hidden rounded-full bg-slate-100"><div className={`h-full rounded-full ${color}`} style={{ width: `${percentage}%` }}/></div><p className="w-12 text-right text-xs font-semibold tabular-nums text-slate-500">{percentage.toFixed(1)}%</p></div></div> })}</div>
        </section>

        <section aria-labelledby="order-type-revenue-heading" className="rounded-xl border border-slate-200 bg-white p-4">
          <h3 id="order-type-revenue-heading" className="font-bold text-[#19285f]">Revenue by order type</h3>
          <div className="mt-4 space-y-4">{[
            ['Registered', report.revenuePayments.byOrderType.registered, 'bg-blue-500'],
            ['Walk-In', report.revenuePayments.byOrderType.walkIn, 'bg-teal-500'],
          ].map(([label, rawValue, color]) => { const value = Number(rawValue); const percentage = orderTypeRevenueTotal === 0 ? 0 : (value / orderTypeRevenueTotal) * 100; return <div key={label}><div className="flex items-center justify-between gap-4 text-sm"><p className="font-semibold text-slate-600">{label}</p><p className="font-bold tabular-nums text-[#1f3177]">{financial(report, value)}</p></div><div className="mt-1.5 flex items-center gap-3"><div className="h-2 flex-1 overflow-hidden rounded-full bg-slate-100"><div className={`h-full rounded-full ${color}`} style={{ width: `${percentage}%` }}/></div><p className="w-12 text-right text-xs font-semibold tabular-nums text-slate-500">{percentage.toFixed(1)}%</p></div></div> })}</div>
        </section>
      </div> : <p className="mt-4" role="status">Financial breakdown is temporarily unavailable.</p>}

      <h3 className="mt-6 font-bold text-[#19285f]">Daily Sales</h3>
      <section aria-labelledby="daily-sales-activity-heading" className="mt-3 rounded-xl border border-slate-200 bg-slate-50/40 p-4">
        <h4 id="daily-sales-activity-heading" className="font-bold text-[#19285f]">Daily sales activity</h4>
        <p className="mt-1 text-sm text-slate-500">Orders received, successful payments, and collected revenue per day.</p>
        <div className="mt-4 grid gap-3 md:grid-cols-2 xl:grid-cols-3">{[
          { title: 'Orders Received', total: report.kpis.ordersReceived, kind: 'orders' as const, accent: '#2563eb', areaAccent: '#bfdbfe', points: report.dailySales.map((row) => ({ date: row.date, value: row.ordersReceived })) },
          ...(report.financialReconciliation ? [
            { title: 'Successful Payments', total: financialCount(report, report.kpis.successfulPaymentCount), kind: 'payments' as const, accent: '#0f766e', areaAccent: '#99f6e4', points: report.dailySales.map((row) => ({ date: row.date, value: row.successfulPayments })) },
            { title: 'Collected Revenue', total: financial(report, report.kpis.collectedRevenue), kind: 'revenue' as const, accent: '#7c3aed', areaAccent: '#ddd6fe', points: report.dailySales.map((row) => ({ date: row.date, value: row.collectedRevenue })) },
          ] : []),
        ].map((chart) => <article key={chart.title} className="flex min-h-52 min-w-0 flex-col rounded-xl border border-slate-200 bg-white p-4"><div className="flex items-start justify-between gap-3"><h5 className="text-sm font-semibold text-slate-600">{chart.title}</h5><p className="shrink-0 font-extrabold tabular-nums text-[#1f3177]">{chart.total}</p></div><div className="mt-3 min-h-0 flex-1"><DailyTrendChart kind={chart.kind} accent={chart.accent} areaAccent={chart.areaAccent} points={chart.points} /></div></article>)}
        </div>

        <details className="group mt-4 overflow-hidden rounded-xl border border-slate-200 bg-white">
          <summary className="flex min-h-12 cursor-pointer list-none items-center justify-between gap-4 px-4 text-sm font-bold text-[#19285f] outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-blue-700 [&::-webkit-details-marker]:hidden"><span>View daily breakdown</span><span aria-hidden="true" className="text-slate-500 transition-transform group-open:rotate-90">›</span></summary>
          <div className="border-t border-slate-200"><TableWrap><table className="min-w-[40rem] w-full text-left"><thead className="bg-[#243b81] text-white"><tr><th className="px-4 py-3">Date</th><th className="px-4 py-3 text-right">Orders Received</th><th className="px-4 py-3 text-right">Successful Payments</th><th className="px-4 py-3 text-right">Collected Revenue</th></tr></thead><tbody className="divide-y divide-slate-200">{report.dailySales.map((row) => <tr key={row.date}><td className="px-4 py-3">{formatDate(row.date)}</td><td className="px-4 py-3 text-right">{row.ordersReceived}</td><td className="px-4 py-3 text-right">{financialCount(report, row.successfulPayments)}</td><td className="px-4 py-3 text-right font-semibold">{financial(report, row.collectedRevenue)}</td></tr>)}</tbody><tfoot className="bg-slate-100 font-bold"><tr><td className="px-4 py-3">Selected-period total</td><td className="px-4 py-3 text-right">{report.kpis.ordersReceived}</td><td className="px-4 py-3 text-right">{financialCount(report, report.kpis.successfulPaymentCount)}</td><td className="px-4 py-3 text-right">{financial(report, report.kpis.collectedRevenue)}</td></tr></tfoot></table></TableWrap></div>
        </details>
      </section>
    </Section>

    <Section number={5} title="Service Performance" subtitle="Performance breakdown by service for the selected reporting period.">
      <TableWrap><table className="min-w-[70rem] w-full text-left">
        <thead className="border-b border-slate-200 bg-slate-100/80 text-[#19285f]"><tr><th className="px-4 py-3 text-sm font-semibold">Service</th><th className="px-4 py-3 text-right text-sm font-semibold">Orders</th><th className="px-4 py-3 text-right text-sm font-semibold">Share</th><th className="px-4 py-3 text-right text-sm font-semibold">Completed</th><th className="px-4 py-3 text-right text-sm font-semibold">Paid Revenue</th><th className="px-4 py-3 text-right text-sm font-semibold">Avg. Order Value</th><th className="px-4 py-3 text-right text-sm font-semibold">Received Output</th></tr></thead>
        <tbody className="divide-y divide-slate-200 bg-white">{report.servicePerformance.map((service) => <tr key={service.serviceCode}>
          <td className="px-4 py-3 font-semibold text-[#19285f]">{service.serviceDisplayName}</td>
          <td className="px-4 py-3 text-right tabular-nums">{service.ordersReceived}</td>
          <td className="w-36 px-4 py-3"><div className="text-right font-semibold tabular-nums text-slate-700">{service.percentageOfOrders.toFixed(2)}%</div><div className="mt-1.5 h-1.5 overflow-hidden rounded-full bg-slate-100"><div className="h-full rounded-full bg-teal-500" style={{ width: `${service.percentageOfOrders}%` }}/></div></td>
          <td className="px-4 py-3 text-right tabular-nums">{service.completedOrders}</td>
          <td className="px-4 py-3 text-right font-semibold tabular-nums text-[#1f3177]">{financial(report, service.collectedRevenue)}</td>
          <td className="px-4 py-3 text-right tabular-nums">{financial(report, service.averageOrderValue)}</td>
          <td className="px-4 py-3 text-right">{service.outputQuantity === null ? 'Not available' : `${quantity.format(service.outputQuantity)} ${service.outputUnit}`}</td>
        </tr>)}</tbody>
      </table></TableWrap>

      <aside aria-labelledby="received-output-note-heading" className="mt-4 flex items-start gap-3 rounded-xl border border-blue-100 bg-blue-50/60 px-4 py-3.5">
        <span aria-hidden="true" className="grid size-8 shrink-0 place-items-center rounded-full bg-white text-blue-700"><svg viewBox="0 0 24 24" className="size-[17px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg></span>
        <div className="min-w-0"><h3 id="received-output-note-heading" className="text-sm font-semibold text-[#19285f]">Received Output</h3><p className="mt-0.5 text-sm leading-6 text-slate-600">Represents the physical workload from orders received during the selected period. Units vary by service and are not directly comparable.</p></div>
      </aside>
    </Section>

    <Section number={6} title="Resource Utilization" subtitle="Material movement and current balances for branch resources.">
      {report.resourceUtilization.length ? <TableWrap><table className="min-w-[90rem] w-full text-left">
        <thead className="border-b border-slate-200 bg-slate-100/80 text-[#19285f]"><tr><th className="px-4 py-3 text-sm font-semibold">Item</th><th className="px-4 py-3 text-sm font-semibold">Category</th><th className="px-4 py-3 text-sm font-semibold">Base Unit</th><th className="px-4 py-3 text-right text-sm font-semibold">Restocked</th><th className="px-4 py-3 text-right text-sm font-semibold">Manual Adjustment</th><th className="px-4 py-3 text-right text-sm font-semibold">System Adjustment</th><th className="px-4 py-3 text-right text-sm font-semibold">Transfer Dispatch</th><th className="px-4 py-3 text-right text-sm font-semibold">Transfer Receipt</th><th className="px-4 py-3 text-right text-sm font-semibold">Transfer Return</th><th className="px-4 py-3 text-right text-sm font-semibold">Automatic Consumption</th><th className="px-4 py-3 text-right text-sm font-semibold">Reporting-Unit Consumption</th><th className="px-4 py-3 text-right text-sm font-semibold">Net Movement</th><th className="px-4 py-3 text-right text-sm font-semibold">Transaction Count</th><th className="border-l border-slate-200 bg-blue-50/50 px-4 py-3 text-right text-sm font-semibold">Current Balance</th></tr></thead>
        <tbody className="divide-y divide-slate-200 bg-white">{report.resourceUtilization.map((item) => {
          const current = report.inventoryStatus.find((inventory) => inventory.itemCode === item.itemCode)
          return <tr key={item.itemCode}><td className="px-4 py-3 font-semibold text-[#19285f]">{item.itemDisplayName}</td><td className="px-4 py-3 text-slate-600">{item.category}</td><td className="px-4 py-3 text-slate-600">{item.baseUnit}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.manualRestock)}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.manualAdjustment)}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.systemAdjustment)}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.transferDispatch)}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.transferReceipt)}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.transferReturn)}</td><td className="px-4 py-3 text-right tabular-nums">{quantity.format(item.automaticConsumption)}</td><td className="px-4 py-3 text-right tabular-nums">{item.consumptionInReportingUnit === null ? 'Not configured' : `${quantity.format(item.consumptionInReportingUnit)} ${item.reportingUnit}`}</td><td className="px-4 py-3 text-right font-semibold tabular-nums">{quantity.format(item.netMovement)} {item.baseUnit}</td><td className="px-4 py-3 text-right tabular-nums">{item.transactionCount}</td><td className="border-l border-slate-200 bg-blue-50/20 px-4 py-3 text-right font-semibold tabular-nums text-[#1f3177]">{current ? `${quantity.format(current.quantityOnHand)} ${item.baseUnit}` : 'Not available'}</td></tr>
        })}</tbody>
      </table></TableWrap> : <div className="rounded-xl border border-slate-200 bg-slate-50/70 px-5 py-8 text-center"><p className="font-semibold text-[#19285f]">No resource movements in this period.</p><p className="mt-1.5 text-sm text-slate-500">Utilization data will appear when inventory movements are recorded for the selected period.</p></div>}

      <aside aria-labelledby="resource-utilization-note-heading" className="mt-4 flex items-start gap-3 rounded-xl border border-blue-100 bg-blue-50/60 px-4 py-3.5">
        <span aria-hidden="true" className="grid size-8 shrink-0 place-items-center rounded-full bg-white text-blue-700"><svg viewBox="0 0 24 24" className="size-[17px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg></span>
        <div className="min-w-0"><h3 id="resource-utilization-note-heading" className="text-sm font-semibold text-[#19285f]">About resource utilization</h3><p className="mt-0.5 text-sm leading-6 text-slate-600">Movement values follow the selected reporting period, while Current Balance reflects the latest branch inventory snapshot. Utilization is derived from {shopName} inventory records and configured consumption rules, not printer-sensor measurements.</p></div>
      </aside>
    </Section>

    <Section number={7} title="Inventory Status" subtitle="Current inventory levels and stock conditions at report generation.">
      <div className="grid gap-3 sm:grid-cols-3">{[
        { label: 'Total Items', value: inventorySummary.total, style: 'border-blue-100 bg-blue-50/60 text-blue-800' },
        { label: 'Low Stock', value: inventorySummary.lowStock, style: 'border-amber-200 bg-amber-50/70 text-amber-900' },
        { label: 'Out of Stock', value: inventorySummary.outOfStock, style: 'border-red-200 bg-red-50/70 text-red-900' },
      ].map((item) => <article key={item.label} className={`rounded-xl border p-4 ${item.style}`}><h3 className="text-xs font-bold uppercase tracking-wide">{item.label}</h3><p className="mt-2 text-3xl font-extrabold tabular-nums">{item.value}</p></article>)}</div>

      <InventoryStatusTable rows={report.inventoryStatus} />

      <div className="mt-4 flex flex-col gap-3 rounded-xl border border-blue-100 bg-blue-50/60 p-4 lg:flex-row lg:items-center lg:justify-between">
        <div className="flex min-w-0 items-start gap-3"><span aria-hidden="true" className="grid size-8 shrink-0 place-items-center rounded-full bg-white text-blue-700"><svg viewBox="0 0 24 24" className="size-[17px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg></span><div className="min-w-0"><h3 className="text-sm font-semibold text-[#19285f]">About inventory status</h3><p className="mt-0.5 text-sm leading-6 text-slate-600">Inventory levels are a current snapshot at report generation and are not limited to the selected reporting period.</p></div></div>
        <Link href="/staff/inventory-transactions" className="inline-flex min-h-10 shrink-0 items-center justify-center gap-2 self-start rounded-lg border border-blue-200 bg-white px-3.5 text-sm font-semibold text-blue-700 outline-none transition-colors hover:border-blue-300 hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 lg:self-auto">View inventory transaction history<span aria-hidden="true">→</span></Link>
      </div>
    </Section>

    <Section number={8} title="Workload & Standard Queue" subtitle="Standard Queue only. Tarpaulin production is reported separately.">
      <div className="grid gap-3 sm:grid-cols-2">{[
        ['Queue Entries in Period', report.queuePerformance.queueEntries],
        ['Current Queue Count', report.queuePerformance.currentQueueCount],
      ].map(([label, value]) => <article key={label} className="rounded-xl border border-slate-200 bg-slate-50/70 p-4"><h3 className="text-sm font-semibold text-slate-600">{label}</h3><p className="mt-2 text-3xl font-extrabold tabular-nums text-[#1f3177]">{value}</p></article>)}</div>

      <h3 className="mt-5 text-sm font-bold uppercase tracking-wide text-[#19285f]">Processing Time</h3>
      <div className="mt-3 grid gap-3 sm:grid-cols-2 xl:grid-cols-4">{[
        { label: 'Average Queue Wait', rawValue: report.queuePerformance.averageQueueWaitSeconds },
        { label: 'Longest Queue Wait', rawValue: report.queuePerformance.longestQueueWaitSeconds },
        { label: 'Average Job Duration', rawValue: report.queuePerformance.averageJobDurationSeconds },
        { label: 'Confirmation-to-Ready', rawValue: report.queuePerformance.averageConfirmationToReadySeconds },
      ].map((item) => <article key={item.label} className="rounded-xl border border-slate-200 bg-white p-4"><h4 className="text-sm font-semibold text-slate-600">{item.label}</h4><p className={`mt-2 font-semibold ${item.rawValue === null ? 'text-base text-slate-500' : 'text-xl tabular-nums text-[#1f3177]'}`}>{formatDuration(item.rawValue)}</p></article>)}</div>
    </Section>

    <Section number={9} title="Tarpaulin Production" subtitle="Separate production activity for tarpaulin orders.">
      <div className="grid gap-3 sm:grid-cols-2">{[
        ['Orders Received', report.tarpaulinProduction.ordersReceived],
        ['Completed Orders', report.tarpaulinProduction.completedOrders],
      ].map(([label, value]) => <article key={label} className="rounded-xl border border-slate-200 bg-slate-50/70 p-4"><h3 className="text-sm font-semibold text-slate-600">{label}</h3><p className="mt-2 text-3xl font-extrabold tabular-nums text-[#1f3177]">{value}</p></article>)}</div>

      <h3 className="mt-5 font-bold text-[#19285f]">Production output</h3>
      <div className="mt-3 grid gap-3 sm:grid-cols-2">{[
        ['Pieces Received', report.tarpaulinProduction.piecesReceived],
        ['Area Received', `${quantity.format(report.tarpaulinProduction.squareFeetReceived)} sq ft`],
      ].map(([label, value]) => <article key={label} className="rounded-xl border border-slate-200 bg-white p-4"><h4 className="text-sm font-semibold text-slate-600">{label}</h4><p className="mt-2 text-xl font-bold tabular-nums text-[#1f3177]">{value}</p></article>)}</div>
    </Section>

    <Section number={10} title="Operational Observations" subtitle="Key findings based on the selected reporting period.">
      <ul className="divide-y divide-slate-200 rounded-xl border border-slate-200 bg-slate-50/70 px-4 sm:px-5">{observations(report).map((item) => <li key={item} className="flex gap-3 py-3.5"><span aria-hidden="true" className="mt-2 size-2 shrink-0 rounded-full bg-teal-600"/><span className="leading-6 text-slate-700">{item}</span></li>)}</ul>
    </Section>

    <footer className="mt-6">
      <div className="rounded-xl border border-slate-200 bg-slate-50/70 p-4 text-sm leading-6 text-slate-600 sm:p-5">
        <h2 className="flex items-center gap-2 font-semibold text-[#19285f]"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-[17px] shrink-0 fill-none stroke-teal-700 stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg>About this report</h2>
        <ul className="mt-2.5 list-disc space-y-1.5 pl-5">
          <li>Current Snapshot values represent branch state at the time this report was generated and are not limited to the selected reporting period.</li>
          <li>Collected Revenue includes successful, nonexceptional payments on noncancelled orders, using original payment dates in Asia/Manila. Average Order Value uses noncancelled operational quotations.</li>
          <li>Walk-In Customer Visits represent Walk-In order/session visits and do not identify unique physical individuals.</li>
          <li>Material utilization is system-derived from inventory records and configured consumption rules, not printer sensor measurements.</li>
          <li>Orders Received, Confirmed, Completed, revenue, inventory movements, and releases use their respective business-event dates in Asia/Manila.</li>
        </ul>
        <p className="mt-4 border-t border-slate-200 pt-3 font-semibold text-slate-700">Internal management report; not an accounting financial statement.</p>
      </div>
    </footer>
    </div>
    <CancelledOrders history={report.cancelledOrders ?? null}/>
  </div></main>
}

export default async function ReportsPage({ searchParams }: { searchParams: SearchParams }) {
  return <BranchReportView searchParams={searchParams} />
}
