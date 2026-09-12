import Link from 'next/link'

import { getBranchAdminContext } from '../../../lib/staff/branch-admin-workspace'
import { getBranchAdminReport, normalizeReportPeriod, type BranchAdminReport } from '../../../lib/staff/branch-admin-reports'
import { PrintReportControl } from './print-report-control'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

const currency = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const reportDate = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium' })
const reportDateTime = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' })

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

function Section({ number, title, children }: { number: number; title: string; children: React.ReactNode }) {
  return <section aria-labelledby={`section-${number}`} className="staff-report-section mt-8 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
    <p className="text-xs font-bold uppercase tracking-[0.14em] text-teal-700">Section {number}</p>
    <h2 id={`section-${number}`} className="mt-1 text-xl font-extrabold text-[#19285f]">{title}</h2>
    <div className="mt-5">{children}</div>
  </section>
}

function MetricGrid({ items }: { items: Array<{ label: string; value: string | number; note?: string }> }) {
  return <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">{items.map((item) => <div key={item.label} className="rounded-xl border border-slate-200 bg-slate-50 p-4">
    <p className="text-sm font-semibold text-slate-600">{item.label}</p><p className="mt-2 text-2xl font-extrabold text-[#1f3177]">{item.value}</p>
    {item.note ? <p className="mt-1 text-xs text-slate-500">{item.note}</p> : null}
  </div>)}</div>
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
    revenueService ? `${revenueService.serviceDisplayName} contributed the highest collected revenue at ${currency.format(revenueService.collectedRevenue)}.` : 'No successful paid revenue was recorded in the selected period.',
    `${report.kpis.lowStockItems} inventory item${report.kpis.lowStockItems === 1 ? ' is' : 's are'} currently at or below the minimum stock threshold.`,
    methods[0][1] > 0 ? `${methods[0][0]} contributed the highest collected payment-method revenue at ${currency.format(methods[0][1])}.` : 'No payment method contributed collected revenue in the selected period.',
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
    highestRevenue
      ? `${highestRevenue.serviceDisplayName} recorded the highest collected service revenue at ${currency.format(highestRevenue.collectedRevenue)}.`
      : 'No successful paid revenue was recorded during the selected period.',
    `${status.processing} order${status.processing === 1 ? ' was' : 's were'} Processing and ${status.readyForClaiming} order${status.readyForClaiming === 1 ? ' was' : 's were'} Ready for Claiming at report generation.`,
    paymentMethods[0][1] > 0
      ? `${paymentMethods[0][0]} contributed the highest collected payment-method revenue at ${currency.format(paymentMethods[0][1])}.`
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

function FormalTable({ children, label }: { children: React.ReactNode; label: string }) {
  return <div className="staff-formal-table-wrap"><table aria-label={label}>{children}</table></div>
}

function FormalPrintReport({ report, preparedBy, documentTitle }: { report: BranchAdminReport; preparedBy: string; documentTitle: string }) {
  const status = report.orderOperations.currentStatusCounts
  const customerPhrase = `${report.kpis.uniqueRegisteredCustomers} registered customer${report.kpis.uniqueRegisteredCustomers === 1 ? '' : 's'} and ${report.kpis.walkInCustomerVisits} Walk-In customer visit${report.kpis.walkInCustomerVisits === 1 ? '' : 's'}`
  const mostFrequent = [...report.servicePerformance].sort((a, b) => b.ordersReceived - a.ordersReceived || a.serviceDisplayName.localeCompare(b.serviceDisplayName))[0]
  const movementTransactionCount = report.resourceUtilization.reduce(
    (total, item) => total + item.transactionCount,
    0,
  )

  return <main className="staff-report-print px-4 py-8 sm:px-6">
    <div className="mx-auto max-w-5xl">
      <PrintReportControl title={documentTitle} />
      <article className="staff-report-document staff-formal-report">
        <header className="staff-formal-cover">
          <p className="staff-formal-brand">SwiftPress</p>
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
          <p>For {formatDate(report.report.startDate)} through {formatDate(report.report.endDate)}, {report.report.branchName} received <strong>{report.kpis.ordersReceived}</strong> orders, completed <strong>{report.kpis.completedOrders}</strong>, and recorded <strong>{currency.format(report.kpis.collectedRevenue)}</strong> in collected revenue. {mostFrequent && mostFrequent.ordersReceived > 0 ? `${mostFrequent.serviceDisplayName} had the highest order volume. ` : 'No service orders were received. '}Customer activity comprised {customerPhrase}. At report generation, <strong>{report.kpis.lowStockItems}</strong> inventory item{report.kpis.lowStockItems === 1 ? ' was' : 's were'} at or below the configured minimum threshold.</p>
        </section>

        <FormalSection number={1} title="Introduction and Report Purpose">
          <p>This report presents the operational, sales, service, inventory, and production performance of {report.report.branchName} for {formatDate(report.report.startDate)} through {formatDate(report.report.endDate)}. It is intended to support branch-level management review using authoritative SwiftPress operational records.</p>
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
            <tr><td>Total collected revenue</td><td>{currency.format(report.revenuePayments.collectedRevenue)}</td><td>Cash</td><td>{currency.format(report.revenuePayments.byPaymentMethod.cash)}</td></tr>
            <tr><td>Successful payments</td><td>{report.revenuePayments.successfulPaymentCount}</td><td>Counter GCash</td><td>{currency.format(report.revenuePayments.byPaymentMethod.gcashCounter)}</td></tr>
            <tr><td>Average order value</td><td>{currency.format(report.revenuePayments.averageOrderValue)}</td><td>Online GCash</td><td>{currency.format(report.revenuePayments.byPaymentMethod.gcashOnline)}</td></tr>
            <tr><td>Registered-order revenue</td><td>{currency.format(report.revenuePayments.byOrderType.registered)}</td><td>Walk-In-order revenue</td><td>{currency.format(report.revenuePayments.byOrderType.walkIn)}</td></tr>
          </tbody></FormalTable>
        </FormalSection>

        <FormalSection number={5} title="Service Performance">
          <FormalTable label="Service performance summary"><thead><tr><th>Service</th><th>Orders</th><th>Completed</th><th>Collected revenue</th></tr></thead><tbody>{report.servicePerformance.map((service) => <tr key={service.serviceCode}><td>{service.serviceDisplayName}</td><td>{service.ordersReceived}</td><td>{service.completedOrders}</td><td>{currency.format(service.collectedRevenue)}</td></tr>)}</tbody></FormalTable>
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
          <p>During the selected period, the branch received {report.kpis.ordersReceived} orders, completed {report.kpis.completedOrders}, and collected {currency.format(report.kpis.collectedRevenue)}. At report generation, {status.processing} order{status.processing === 1 ? ' remained' : 's remained'} Processing, {status.readyForClaiming} {status.readyForClaiming === 1 ? 'was' : 'were'} Ready for Claiming, and {report.queuePerformance.currentQueueCount} {report.queuePerformance.currentQueueCount === 1 ? 'was' : 'were'} waiting in the Standard queue. The current inventory snapshot identified {report.kpis.lowStockItems} item{report.kpis.lowStockItems === 1 ? '' : 's'} at or below minimum threshold.</p>
        </FormalSection>

        <FormalSection number={9} title="Recommendations / Management Actions">
          <ol className="staff-formal-findings">{managementActions(report).map((action) => <li key={action}>{action}</li>)}</ol>
        </FormalSection>

        <section className="staff-formal-appendix"><h2>Appendix A — Daily Sales</h2><FormalTable label="Daily sales detail"><thead><tr><th>Date</th><th>Orders received</th><th>Successful payments</th><th>Collected revenue</th></tr></thead><tbody>{report.dailySales.map((row) => <tr key={row.date}><td>{formatDate(row.date)}</td><td>{row.ordersReceived}</td><td>{row.successfulPayments}</td><td>{currency.format(row.collectedRevenue)}</td></tr>)}</tbody><tfoot><tr><th>Selected-period total</th><th>{report.kpis.ordersReceived}</th><th>{report.kpis.successfulPaymentCount}</th><th>{currency.format(report.kpis.collectedRevenue)}</th></tr></tfoot></FormalTable></section>

        <section className="staff-formal-appendix"><h2>Appendix B — Service Detail</h2><FormalTable label="Service volume detail"><thead><tr><th>Service</th><th>Orders</th><th>Share</th><th>Completed</th><th>Received output</th></tr></thead><tbody>{report.servicePerformance.map((service) => <tr key={service.serviceCode}><td>{service.serviceDisplayName}</td><td>{service.ordersReceived}</td><td>{service.percentageOfOrders.toFixed(2)}%</td><td>{service.completedOrders}</td><td>{service.outputQuantity === null ? 'Not available' : `${quantity.format(service.outputQuantity)} ${service.outputUnit}`}</td></tr>)}</tbody></FormalTable><FormalTable label="Service revenue detail"><thead><tr><th>Service</th><th>Successful payments</th><th>Collected revenue</th><th>Average order value</th></tr></thead><tbody>{report.servicePerformance.map((service) => <tr key={service.serviceCode}><td>{service.serviceDisplayName}</td><td>{service.successfulPayments}</td><td>{currency.format(service.collectedRevenue)}</td><td>{currency.format(service.averageOrderValue)}</td></tr>)}</tbody></FormalTable></section>

        <section className="staff-formal-appendix"><h2>Appendix C — Inventory Movements</h2>{report.resourceUtilization.length ? <><FormalTable label="Inventory movement quantities"><thead><tr><th>Item / base unit</th><th>Restocked</th><th>Adjustment</th><th>Consumption</th><th>Net movement</th></tr></thead><tbody>{report.resourceUtilization.map((item) => <tr key={item.itemCode}><td>{item.itemDisplayName}<small>{item.baseUnit}</small></td><td>{quantity.format(item.manualRestock)}</td><td>{quantity.format(item.manualAdjustment)}</td><td>{quantity.format(item.automaticConsumption)}</td><td>{quantity.format(item.netMovement)}</td></tr>)}</tbody></FormalTable><FormalTable label="Inventory movement reporting detail"><thead><tr><th>Item</th><th>Reporting-unit consumption</th><th>Transaction count</th></tr></thead><tbody>{report.resourceUtilization.map((item) => <tr key={item.itemCode}><td>{item.itemDisplayName}</td><td>{item.consumptionInReportingUnit === null ? 'Not configured' : `${quantity.format(item.consumptionInReportingUnit)} ${item.reportingUnit}`}</td><td>{item.transactionCount}</td></tr>)}</tbody></FormalTable></> : <p>No inventory movements were recorded during the selected period.</p>}</section>

        <section className="staff-formal-appendix"><h2>Appendix D — Inventory Status</h2><p>Current snapshot at report generation; not limited to the selected period.</p><FormalTable label="Inventory status detail"><thead><tr><th>Item</th><th>Unit</th><th>On hand</th><th>Minimum</th><th>Status</th></tr></thead><tbody>{report.inventoryStatus.map((item) => <tr key={item.itemCode}><td>{item.itemDisplayName}</td><td>{item.baseUnit}{item.reportingUnit ? ` / ${item.reportingUnit}` : ''}</td><td>{quantity.format(item.quantityOnHand)}</td><td>{quantity.format(item.minimumThreshold)}</td><td>{stockLabel(item.stockStatus)}</td></tr>)}</tbody></FormalTable></section>

        <footer className="staff-formal-notes"><h2>Report Notes</h2><ul>
          <li>Current Snapshot values represent branch state at report generation and are not limited to the selected reporting period.</li>
          <li>Collected Revenue includes successful SwiftPress payments based on payment date.</li>
          <li>Walk-In Customer Visits represent order/session visits, not unique physical people.</li>
          <li>Material utilization is derived from inventory records and configured consumption rules, not physical printer-sensor measurements.</li>
          <li>Business-event dates use Asia/Manila calendar dates.</li>
        </ul><p><strong>Internal management report; not an accounting financial statement.</strong></p></footer>
      </article>
    </div>
  </main>
}

export async function BranchReportView({ searchParams, printMode = false }: { searchParams: SearchParams; printMode?: boolean }) {
  const params = await searchParams
  const period = normalizeReportPeriod({ period: params.period, from: params.from, to: params.to })
  const [context, report] = await Promise.all([getBranchAdminContext(), getBranchAdminReport(period)])
  const mostFrequent = [...report.servicePerformance].sort((a, b) => b.ordersReceived - a.ordersReceived)[0]
  const customerPhrase = `${report.kpis.uniqueRegisteredCustomers} registered customer${report.kpis.uniqueRegisteredCustomers === 1 ? '' : 's'} and ${report.kpis.walkInCustomerVisits} Walk-In customer visit${report.kpis.walkInCustomerVisits === 1 ? '' : 's'}`
  const periodLinks = [
    ['day', 'Current Day'], ['week', 'Current Week'], ['month', 'Current Calendar Month'],
  ] as const
  const status = report.orderOperations.currentStatusCounts
  const printUrl = `/staff/reports/print?period=custom&from=${period.startDate}&to=${period.endDate}`
  const documentTitle = `SwiftPress - ${report.report.branchName} - Branch Performance Report - ${period.startDate} to ${period.endDate}`

  if (printMode) return <FormalPrintReport report={report} preparedBy={context.displayName} documentTitle={documentTitle} />

  return <main className="px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto max-w-7xl">
    <section aria-labelledby="period-heading" className="mb-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="flex flex-wrap items-center justify-between gap-3"><h2 id="period-heading" className="font-extrabold text-[#19285f]">Reporting period</h2><Link href={printUrl} target="_blank" rel="noopener" className="inline-flex min-h-11 items-center rounded-lg bg-[#123f5b] px-5 text-sm font-bold text-white hover:bg-[#0d3045]">Export PDF</Link></div>
      {period.customRangeInvalid ? <p role="alert" className="mt-3 rounded-lg border border-amber-300 bg-amber-50 px-4 py-3 text-sm font-semibold text-amber-900">The custom date range was invalid. Showing the current calendar month instead.</p> : null}
      <div className="mt-3 flex flex-wrap gap-2">{periodLinks.map(([mode, label]) => <Link key={mode} href={`/staff/reports?period=${mode}`} aria-current={period.mode === mode ? 'page' : undefined} className={`inline-flex min-h-11 items-center rounded-lg border px-4 text-sm font-bold ${period.mode === mode ? 'border-blue-700 bg-blue-700 text-white' : 'border-slate-300 bg-white text-slate-700 hover:bg-slate-50'}`}>{label}</Link>)}</div>
      <form method="get" action="/staff/reports" className="mt-4 grid gap-3 sm:grid-cols-[1fr_1fr_auto] sm:items-end">
        <input type="hidden" name="period" value="custom" />
        <label className="text-sm font-semibold text-slate-700">From<input required type="date" name="from" defaultValue={period.mode === 'custom' ? period.startDate : ''} className="mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-200" /></label>
        <label className="text-sm font-semibold text-slate-700">To<input required type="date" name="to" defaultValue={period.mode === 'custom' ? period.endDate : ''} className="mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 outline-none focus:border-blue-600 focus:ring-2 focus:ring-blue-200" /></label>
        <button type="submit" className="min-h-11 rounded-lg bg-[#315fdc] px-5 font-bold text-white hover:bg-[#2449b5] focus:outline-none focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2">Apply custom range</button>
      </form>
    </section>
    <div className="staff-report-document">
    <header className="rounded-2xl border border-[#123f5b] bg-white p-5 shadow-sm sm:p-7">
      <p className="text-sm font-extrabold uppercase tracking-[0.16em] text-teal-700">SwiftPress</p>
      <h1 className="mt-2 text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Branch Performance &amp; Operations Report</h1>
      <div className="mt-6 grid gap-x-8 gap-y-4 border-t border-slate-200 pt-5 text-sm sm:grid-cols-2 lg:grid-cols-3">
        <div><p className="font-semibold text-slate-500">Branch</p><p className="mt-1 font-bold text-slate-900">{report.report.branchName}</p></div>
        <div><p className="font-semibold text-slate-500">Branch address</p><p className="mt-1 font-bold text-slate-900">{report.report.branchAddress}</p></div>
        <div><p className="font-semibold text-slate-500">Reporting Period</p><p className="mt-1 font-bold text-slate-900">{formatDate(report.report.startDate)} – {formatDate(report.report.endDate)}</p><p className="text-slate-600">Asia/Manila calendar dates</p></div>
        <div><p className="font-semibold text-slate-500">Generated</p><p className="mt-1 font-bold text-slate-900">{reportDateTime.format(new Date(report.report.generatedAt))}</p><p className="text-slate-600">Asia/Manila</p></div>
        <div><p className="font-semibold text-slate-500">Prepared by</p><p className="mt-1 font-bold text-slate-900">{context.displayName}</p></div>
        <div><p className="font-semibold text-slate-500">Currency</p><p className="mt-1 font-bold text-slate-900">PHP</p></div>
      </div>
    </header>

    <section aria-labelledby="summary-heading" className="mt-8 rounded-2xl border border-[#b8d8d3] bg-[#effaf8] p-5 sm:p-6">
      <p className="text-xs font-bold uppercase tracking-[0.14em] text-teal-700">Executive Summary</p>
      <h2 id="summary-heading" className="sr-only">Executive summary</h2>
      <p className="mt-2 leading-7 text-slate-800">For the selected reporting period, {report.report.branchName} received <strong>{report.kpis.ordersReceived}</strong> orders and completed <strong>{report.kpis.completedOrders}</strong> orders, with collected revenue of <strong>{currency.format(report.kpis.collectedRevenue)}</strong>. {mostFrequent && mostFrequent.ordersReceived > 0 ? `${mostFrequent.serviceDisplayName} was the most frequently ordered service. ` : 'No service orders were received. '}The branch served {customerPhrase}. As of report generation, {report.kpis.lowStockItems} inventory item{report.kpis.lowStockItems === 1 ? ' is' : 's are'} at or below the minimum stock threshold.</p>
    </section>

    <Section number={1} title="Key Performance Indicators">
      <h3 className="mb-3 font-bold text-slate-800">Selected-period activity</h3>
      <MetricGrid items={[
        { label: 'Orders Received', value: report.kpis.ordersReceived }, { label: 'Confirmed Orders', value: report.kpis.confirmedOrders },
        { label: 'Completed Orders', value: report.kpis.completedOrders }, { label: 'Collected Revenue', value: currency.format(report.kpis.collectedRevenue) },
        { label: 'Successful Payments', value: report.kpis.successfulPaymentCount }, { label: 'Average Order Value', value: currency.format(report.kpis.averageOrderValue) },
        { label: 'Registered Orders', value: report.kpis.registeredOrders }, { label: 'Walk-In Orders', value: report.kpis.walkInOrders },
        { label: 'Unique Registered Customers', value: report.kpis.uniqueRegisteredCustomers }, { label: 'Walk-In Customer Visits', value: report.kpis.walkInCustomerVisits },
        { label: 'Total Customers Served', value: report.kpis.totalCustomersServed }, { label: 'Released Orders', value: report.kpis.releasedOrders },
      ]} />
      <h3 className="mb-3 mt-7 font-bold text-slate-800">Current snapshot</h3>
      <MetricGrid items={[{ label: 'Active Orders', value: report.kpis.activeOrders, note: 'Current branch state' }, { label: 'Current Standard Queue', value: report.kpis.currentQueueCount, note: 'Tarpaulin excluded' }, { label: 'Low-Stock Items', value: report.kpis.lowStockItems, note: 'At or below threshold' }]} />
    </Section>

    <Section number={2} title="Order Operations">
      <div className="grid gap-6 lg:grid-cols-2"><div><h3 className="font-bold text-slate-800">Current status snapshot</h3><dl className="mt-3 divide-y divide-slate-200 rounded-xl border border-slate-200">{[
        ['Pending', status.pending], ['Confirmed', status.confirmed], ['Processing', status.processing], ['Ready for Claiming', status.readyForClaiming], ['Completed', status.completed],
      ].map(([label, value]) => <div key={label} className="flex justify-between px-4 py-3"><dt>{label}</dt><dd className="font-bold tabular-nums">{value}</dd></div>)}</dl></div>
      <div><h3 className="font-bold text-slate-800">Selected-period activity</h3><dl className="mt-3 divide-y divide-slate-200 rounded-xl border border-slate-200">{[
        ['Orders Received', report.kpis.ordersReceived], ['Orders Confirmed', report.kpis.confirmedOrders], ['Orders Completed', report.kpis.completedOrders], ['Registered Orders', report.kpis.registeredOrders], ['Walk-In Orders', report.kpis.walkInOrders],
      ].map(([label, value]) => <div key={label} className="flex justify-between px-4 py-3"><dt>{label}</dt><dd className="font-bold tabular-nums">{value}</dd></div>)}</dl><div className="mt-4 rounded-xl bg-slate-100 p-4"><p className="text-sm font-semibold text-slate-600">Peak Ordering Hour</p><p className="mt-1 font-bold text-[#19285f]">{peakHour(report.orderOperations.peakOrderingHour)}</p></div></div></div>
    </Section>

    <Section number={3} title="Customer Activity"><MetricGrid items={[
      { label: 'Unique Registered Customers', value: report.customerActivity.uniqueRegisteredCustomers },
      { label: 'Walk-In Customer Visits', value: report.customerActivity.walkInCustomerVisits },
      { label: 'Total Customers Served', value: report.customerActivity.totalCustomersServed },
    ]} /><p className="mt-4 text-sm text-slate-500">Customer activity is aggregate-only. Walk-In visits are order/session visits, not counts of unique physical people.</p></Section>

    <Section number={4} title="Revenue & Payments">
      <MetricGrid items={[{ label: 'Total Collected Revenue', value: currency.format(report.revenuePayments.collectedRevenue) }, { label: 'Successful Payments', value: report.revenuePayments.successfulPaymentCount }, { label: 'Average Order Value', value: currency.format(report.revenuePayments.averageOrderValue) }]} />
      <div className="mt-6 grid gap-6 lg:grid-cols-2"><div><h3 className="mb-3 font-bold">Revenue by payment method</h3><TableWrap><table className="w-full text-left"><thead className="bg-[#243b81] text-white"><tr><th className="px-4 py-3">Method</th><th className="px-4 py-3 text-right">Collected Revenue</th></tr></thead><tbody className="divide-y divide-slate-200">{[
        ['Cash', report.revenuePayments.byPaymentMethod.cash], ['Counter GCash', report.revenuePayments.byPaymentMethod.gcashCounter], ['Online GCash', report.revenuePayments.byPaymentMethod.gcashOnline],
      ].map(([label, value]) => <tr key={label}><td className="px-4 py-3">{label}</td><td className="px-4 py-3 text-right font-semibold">{currency.format(Number(value))}</td></tr>)}</tbody></table></TableWrap></div>
      <div><h3 className="mb-3 font-bold">Revenue by order type</h3><TableWrap><table className="w-full text-left"><thead className="bg-[#243b81] text-white"><tr><th className="px-4 py-3">Order Type</th><th className="px-4 py-3 text-right">Collected Revenue</th></tr></thead><tbody className="divide-y divide-slate-200"><tr><td className="px-4 py-3">Registered</td><td className="px-4 py-3 text-right font-semibold">{currency.format(report.revenuePayments.byOrderType.registered)}</td></tr><tr><td className="px-4 py-3">Walk-In</td><td className="px-4 py-3 text-right font-semibold">{currency.format(report.revenuePayments.byOrderType.walkIn)}</td></tr></tbody></table></TableWrap></div></div>
      <h3 className="mb-3 mt-7 font-bold">Daily sales</h3><TableWrap><table className="min-w-[40rem] w-full text-left"><thead className="bg-[#243b81] text-white"><tr><th className="px-4 py-3">Date</th><th className="px-4 py-3 text-right">Orders Received</th><th className="px-4 py-3 text-right">Successful Payments</th><th className="px-4 py-3 text-right">Collected Revenue</th></tr></thead><tbody className="divide-y divide-slate-200">{report.dailySales.map((row) => <tr key={row.date}><td className="px-4 py-3">{formatDate(row.date)}</td><td className="px-4 py-3 text-right">{row.ordersReceived}</td><td className="px-4 py-3 text-right">{row.successfulPayments}</td><td className="px-4 py-3 text-right font-semibold">{currency.format(row.collectedRevenue)}</td></tr>)}</tbody><tfoot className="bg-slate-100 font-bold"><tr><td className="px-4 py-3">Selected-period total</td><td className="px-4 py-3 text-right">{report.kpis.ordersReceived}</td><td className="px-4 py-3 text-right">{report.kpis.successfulPaymentCount}</td><td className="px-4 py-3 text-right">{currency.format(report.kpis.collectedRevenue)}</td></tr></tfoot></table></TableWrap>
    </Section>

    <Section number={5} title="Service Performance"><TableWrap><table className="min-w-[70rem] w-full text-left"><thead className="bg-[#243b81] text-white"><tr><th className="px-4 py-3">Service</th><th className="px-4 py-3 text-right">Orders</th><th className="px-4 py-3 text-right">Share</th><th className="px-4 py-3 text-right">Completed</th><th className="px-4 py-3 text-right">Paid Revenue</th><th className="px-4 py-3 text-right">Avg. Order Value</th><th className="px-4 py-3 text-right">Received Output</th></tr></thead><tbody className="divide-y divide-slate-200">{report.servicePerformance.map((service) => <tr key={service.serviceCode}><td className="px-4 py-3 font-semibold">{service.serviceDisplayName}</td><td className="px-4 py-3 text-right">{service.ordersReceived}</td><td className="px-4 py-3 text-right">{service.percentageOfOrders.toFixed(2)}%</td><td className="px-4 py-3 text-right">{service.completedOrders}</td><td className="px-4 py-3 text-right">{currency.format(service.collectedRevenue)}</td><td className="px-4 py-3 text-right">{currency.format(service.averageOrderValue)}</td><td className="px-4 py-3 text-right">{service.outputQuantity === null ? 'Not available' : `${quantity.format(service.outputQuantity)} ${service.outputUnit}`}</td></tr>)}</tbody></table></TableWrap><p className="mt-3 text-sm text-slate-500">Received Output reflects the physical workload represented by orders received during the selected period. Units differ by service and are not compared across unlike units.</p></Section>

    <Section number={6} title="Resource Utilization"><p className="mb-4 text-sm text-slate-500">Movement columns cover the selected reporting period. Current Balance is a current snapshot at report generation.</p>{report.resourceUtilization.length ? <TableWrap><table className="min-w-[90rem] w-full text-left"><thead className="bg-[#243b81] text-white"><tr><th className="px-4 py-3">Item</th><th className="px-4 py-3">Category</th><th className="px-4 py-3">Base Unit</th><th className="px-4 py-3 text-right">Restocked</th><th className="px-4 py-3 text-right">Manual Adjustment</th><th className="px-4 py-3 text-right">Automatic Consumption</th><th className="px-4 py-3 text-right">Reporting-Unit Consumption</th><th className="px-4 py-3 text-right">Net Movement</th><th className="px-4 py-3 text-right">Transaction Count</th><th className="px-4 py-3 text-right">Current Balance</th></tr></thead><tbody className="divide-y divide-slate-200">{report.resourceUtilization.map((item) => {
        const current = report.inventoryStatus.find((inventory) => inventory.itemCode === item.itemCode)
        return <tr key={item.itemCode}><td className="px-4 py-3 font-semibold">{item.itemDisplayName}</td><td className="px-4 py-3">{item.category}</td><td className="px-4 py-3">{item.baseUnit}</td><td className="px-4 py-3 text-right">{quantity.format(item.manualRestock)}</td><td className="px-4 py-3 text-right">{quantity.format(item.manualAdjustment)}</td><td className="px-4 py-3 text-right">{quantity.format(item.automaticConsumption)}</td><td className="px-4 py-3 text-right">{item.consumptionInReportingUnit === null ? 'Not configured' : `${quantity.format(item.consumptionInReportingUnit)} ${item.reportingUnit}`}</td><td className="px-4 py-3 text-right">{quantity.format(item.netMovement)} {item.baseUnit}</td><td className="px-4 py-3 text-right">{item.transactionCount}</td><td className="px-4 py-3 text-right">{current ? `${quantity.format(current.quantityOnHand)} ${item.baseUnit}` : 'Not available'}</td></tr>
      })}</tbody></table></TableWrap> : <p className="rounded-xl bg-slate-50 p-6 text-center text-slate-500">No inventory movements were recorded in this period.</p>}<p className="mt-4 text-sm text-slate-500">Material utilization is derived from SwiftPress inventory records and configured consumption rules; it is not a physical printer-sensor measurement.</p></Section>

    <Section number={7} title="Inventory Status"><p className="mb-4 rounded-lg bg-amber-50 px-4 py-3 text-sm font-semibold text-amber-900">Current snapshot at report generation; not limited to the selected period.</p><TableWrap><table className="min-w-[54rem] w-full text-left"><thead className="bg-[#243b81] text-white"><tr><th className="px-4 py-3">Item</th><th className="px-4 py-3">Base / Reporting Unit</th><th className="px-4 py-3 text-right">Quantity on Hand</th><th className="px-4 py-3 text-right">Minimum Threshold</th><th className="px-4 py-3">Stock Status</th></tr></thead><tbody className="divide-y divide-slate-200">{report.inventoryStatus.map((item) => <tr key={item.itemCode}><td className="px-4 py-3 font-semibold">{item.itemDisplayName}</td><td className="px-4 py-3">{item.baseUnit}{item.reportingUnit ? ` / ${item.reportingUnit}` : ''}</td><td className="px-4 py-3 text-right">{quantity.format(item.quantityOnHand)} {item.baseUnit}</td><td className="px-4 py-3 text-right">{quantity.format(item.minimumThreshold)} {item.baseUnit}</td><td className="px-4 py-3"><span className={`rounded-full px-3 py-1 text-xs font-bold ${item.stockStatus === 'in_stock' ? 'bg-emerald-100 text-emerald-800' : item.stockStatus === 'low_stock' ? 'bg-amber-100 text-amber-800' : 'bg-red-100 text-red-800'}`}>{stockLabel(item.stockStatus)}</span></td></tr>)}</tbody></table></TableWrap><Link href="/staff/inventory-transactions" className="mt-4 inline-flex min-h-11 items-center font-bold text-blue-700 hover:underline">View detailed inventory transaction history</Link></Section>

    <Section number={8} title="Workload & Standard Queue"><p className="mb-4 text-sm text-slate-500">Standard Queue only. Tarpaulin production is reported separately.</p><MetricGrid items={[
      { label: 'Queue Entries in Period', value: report.queuePerformance.queueEntries }, { label: 'Current Queue Count', value: report.queuePerformance.currentQueueCount, note: 'Current snapshot' },
      { label: 'Average Queue Wait', value: formatDuration(report.queuePerformance.averageQueueWaitSeconds) }, { label: 'Longest Queue Wait', value: formatDuration(report.queuePerformance.longestQueueWaitSeconds) },
      { label: 'Average Job Duration', value: formatDuration(report.queuePerformance.averageJobDurationSeconds) }, { label: 'Avg. Confirmation-to-Ready', value: formatDuration(report.queuePerformance.averageConfirmationToReadySeconds) },
    ]} /></Section>

    <Section number={9} title="Tarpaulin Production"><MetricGrid items={[
      { label: 'Orders Received', value: report.tarpaulinProduction.ordersReceived }, { label: 'Completed Orders', value: report.tarpaulinProduction.completedOrders },
      { label: 'Pieces Received', value: report.tarpaulinProduction.piecesReceived }, { label: 'Area Received', value: `${quantity.format(report.tarpaulinProduction.squareFeetReceived)} sq ft` },
    ]} /><p className="mt-4 text-sm text-slate-500">Tarpaulin uses its separate production lane and is excluded from Standard Queue figures.</p></Section>

    <Section number={10} title="Operational Observations"><ul className="space-y-3">{observations(report).map((item) => <li key={item} className="flex gap-3 rounded-xl bg-slate-50 p-4"><span aria-hidden="true" className="mt-2 size-2 shrink-0 rounded-full bg-teal-600"/><span>{item}</span></li>)}</ul></Section>

    <footer className="mt-8 rounded-2xl border border-slate-300 bg-slate-100 p-5 text-sm leading-6 text-slate-600 sm:p-6">
      <h2 className="font-extrabold text-[#19285f]">Report Notes</h2><ul className="mt-3 list-disc space-y-1 pl-5">
        <li>Current Snapshot values represent branch state at the time this report was generated and are not limited to the selected reporting period.</li>
        <li>Collected Revenue includes successful SwiftPress payments based on payment date.</li>
        <li>Walk-In Customer Visits represent Walk-In order/session visits and do not identify unique physical individuals.</li>
        <li>Material utilization is system-derived from inventory records and configured consumption rules, not printer sensor measurements.</li>
        <li>Orders Received, Confirmed, Completed, revenue, inventory movements, and releases use their respective business-event dates in Asia/Manila.</li>
      </ul><p className="mt-5 font-bold text-slate-800">Internal management report; not an accounting financial statement.</p>
    </footer>
    </div>
  </div></main>
}

export default async function ReportsPage({ searchParams }: { searchParams: SearchParams }) {
  return <BranchReportView searchParams={searchParams} />
}
