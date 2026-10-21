import { selectedReportAnalysis } from '../../../../lib/reporting/category-analysis'
import { reportFinancialValue } from '../../../../lib/payments/reporting-classification'
import { CancelledOrders } from '../../../../components/order/cancelled-orders'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import type { ReactNode } from 'react'

import { ReportPrintControl } from '../../../../components/super-admin/report-print-control'
import { requireSuperAdmin } from '../../../../lib/auth/super-admin'
import { getSuperAdminReport, normalizeBranch, parsePrintableReportPeriod, type SuperAdminReport } from '../../../../lib/super-admin/reporting-and-export'
import { parseSuperAdminReportCategories, parseSuperAdminReportSelection, superAdminReportCategories, type SuperAdminReportCategorySelection, type SuperAdminReportSelection, type SuperAdminReportSectionId } from '../../../../lib/super-admin/selective-report-sections'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

const currency = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
const financial = (report: SuperAdminReport, amount: number) => reportFinancialValue(report.financialReconciliation, amount, currency)
const financialCount = (report: SuperAdminReport, count: number) => reportFinancialValue(report.financialReconciliation, count)
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const date = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium' })
const dateTime = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' })
const hour = new Intl.DateTimeFormat('en-PH', { timeZone: 'UTC', hour: 'numeric', hour12: true })

function formatDate(value: string) { return date.format(new Date(`${value}T00:00:00+08:00`)) }
function duration(seconds: number | null) {
  if (seconds === null) return 'Not available'
  const minutes = Math.round(seconds / 60)
  return minutes < 60 ? `${minutes} min` : `${Math.floor(minutes / 60)} hr ${minutes % 60} min`
}
function peakHour(value: number | null) {
  if (value === null) return 'Not available'
  return `${hour.format(new Date(Date.UTC(2020, 0, 1, value)))}–${hour.format(new Date(Date.UTC(2020, 0, 1, value + 1)))}`
}
function counted(count: number, noun: string) { return `${count} ${noun}${count === 1 ? '' : 's'}` }
function orderStatus(count: number, state: string) { return `${counted(count, 'order')} ${count === 1 ? 'was' : 'were'} ${state}` }
function highest<T>(rows: T[], value: (row: T) => number, label: (row: T) => string): T | undefined {
  return [...rows].filter((row) => value(row) > 0).sort((a, b) => value(b) - value(a) || label(a).localeCompare(label(b)))[0]
}
function Section({ number, title, children }: { number: number; title: string; children: ReactNode }) {
  return <section className="staff-formal-section" aria-labelledby={`section-${number}`}>
    <h2 id={`section-${number}`}>{number}. {title}</h2>{children}
  </section>
}
function Table({ label, columns, rows, footer }: { label: string; columns: string[]; rows: ReactNode[][]; footer?: ReactNode[] }) {
  return <div className="staff-formal-table-wrap"><table aria-label={label}>
    <thead><tr>{columns.map((column, columnIndex) => <th scope="col" key={`${column}-${columnIndex}`}>{column}</th>)}</tr></thead>
    <tbody>{rows.length ? rows.map((row, index) => <tr key={index}>{row.map((cell, cellIndex) => <td key={cellIndex}>{cell}</td>)}</tr>)
      : <tr><td colSpan={columns.length}>No records for the selected reporting scope.</td></tr>}</tbody>
    {footer ? <tfoot><tr>{footer.map((cell, index) => <th key={index}>{cell}</th>)}</tr></tfoot> : null}
  </table></div>
}
function Appendix({ letter, title, children }: { letter: string; title: string; children: ReactNode }) {
  return <section className="staff-formal-appendix" aria-labelledby={`appendix-${letter}`}>
    <h2 id={`appendix-${letter}`}>Appendix {letter} — {title}</h2>{children}
  </section>
}

function findings(report: SuperAdminReport) {
  const service = highest(report.service_performance, (row) => row.orders_received, (row) => row.service_display_name)
  const revenue = highest(report.service_performance, (row) => row.collected_revenue, (row) => row.service_display_name)
  const branch = highest(report.branch_performance, (row) => row.orders_received, (row) => row.branch_name)
  const methods = [
    ['Cash', report.revenue_payments.by_payment_method.cash] as const,
    ['Counter GCash', report.revenue_payments.by_payment_method.gcash_counter] as const,
    ['Online GCash', report.revenue_payments.by_payment_method.gcash_online] as const,
  ].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
  const status = report.order_operations.current_status_counts
  return [
    service ? `${service.service_display_name} recorded the highest order volume with ${counted(service.orders_received, 'order')}.` : 'No service orders were received during the selected period.',
    !report.financialReconciliation ? 'Service revenue is temporarily unavailable.' : revenue ? `${revenue.service_display_name} recorded the highest collected service revenue at ${financial(report, revenue.collected_revenue)}.` : 'No collected service revenue was recorded during the selected period.',
    `At report generation, ${orderStatus(status.processing, 'Processing')}, ${orderStatus(status.ready_for_claiming, 'Ready for Claiming')}, and ${orderStatus(report.kpis.current_standard_queue_count, 'in the Standard queue')}.`,
    !report.financialReconciliation ? 'Revenue by Payment Method is temporarily unavailable.' : methods[0][1] > 0 ? `${methods[0][0]} recorded the highest payment-method revenue at ${financial(report, methods[0][1])}.` : 'No payment method recorded collected revenue during the selected period.',
    `The current inventory snapshot contains ${counted(report.kpis.low_stock_items, 'low-stock branch-item record')} and ${counted(report.kpis.out_of_stock_items, 'out-of-stock branch-item record')}.`,
    report.report.scope === 'all_branches'
      ? branch ? `${branch.branch_name} recorded the highest branch order volume with ${counted(branch.orders_received, 'order')}, representing ${((branch.orders_received / report.kpis.orders_received) * 100).toFixed(2)}% of all-scope orders.` : 'No branch recorded orders during the selected period.'
      : `The selected reporting scope is ${report.report.selected_branch_name ?? report.branch_performance[0]?.branch_name ?? 'the selected branch'}; its branch record shows ${counted(report.branch_performance[0]?.orders_received ?? 0, 'order')} received.`,
  ]
}

function actions(report: SuperAdminReport) {
  const result: string[] = []
  const service = highest(report.service_performance, (row) => row.orders_received, (row) => row.service_display_name)
  const branch = highest(report.branch_performance, (row) => row.orders_received, (row) => row.branch_name)
  const exceptions = report.kpis.low_stock_items + report.kpis.out_of_stock_items
  if (exceptions > 0) result.push(`Prioritize replenishment review for the ${counted(exceptions, 'affected low-stock or out-of-stock branch-item record')}.`)
  if (report.kpis.current_standard_queue_count > 0) result.push(`Monitor the ${counted(report.kpis.current_standard_queue_count, 'order')} in the current Standard queue and processing throughput.`)
  if (service) result.push(`Monitor ${service.service_display_name} workload and its applicable consumables; it recorded the highest service order volume.`)
  if (report.report.scope === 'all_branches' && branch) result.push(`Review cross-branch workload distribution using the branch-performance data, including ${branch.branch_name}'s ${counted(branch.orders_received, 'order')}.`)
  if (report.order_operations.current_status_counts.ready_for_claiming > 0 && result.length < 4) result.push(`Review the ${counted(report.order_operations.current_status_counts.ready_for_claiming, 'order')} currently Ready for Claiming.`)
  if (result.length < 3) result.push('Continue routine review of operational status, payment activity, and inventory records.')
  if (result.length < 3) result.push('Continue routine review of service and branch activity for the selected reporting scope.')
  return result.slice(0, 4)
}

function FormalReport({ shopName, report, backHref, selection }: { shopName: string; report: SuperAdminReport; backHref: string; selection: SuperAdminReportSelection }) {
  const includeSection = (id: SuperAdminReportSectionId) => selection.mode === 'full' || (selection.mode === 'selected' && selection.sections.includes(id))
  const includeAppendix = (letter: string) => selection.mode === 'full' || (selection.mode === 'selected' && selection.appendices.includes(letter))
  const selectedBranch = report.branches.find((row) => row.id === report.report.selected_branch_id)
  const scope = report.report.scope === 'all_branches' ? 'All branches' : report.report.selected_branch_name ?? selectedBranch?.name ?? 'Selected branch'
  const period = `${formatDate(report.report.start_date)} – ${formatDate(report.report.end_date)}`
  const service = highest(report.service_performance, (row) => row.orders_received, (row) => row.service_display_name)
  const branch = highest(report.branch_performance, (row) => row.orders_received, (row) => row.branch_name)
  const status = report.order_operations.current_status_counts
  const movements = report.resource_utilization.filter((row) => row.transaction_count > 0).length
  const transactions = report.resource_utilization.reduce((sum, row) => sum + row.transaction_count, 0)
  const dailyTotal = report.daily_sales.reduce((total, row) => ({
    orders: total.orders + row.orders_received, payments: total.payments + row.successful_payments,
    revenue: total.revenue + row.collected_revenue,
  }), { orders: 0, payments: 0, revenue: 0 })

  return <main className="staff-report-print px-4 py-8 sm:px-6"><div className="mx-auto max-w-5xl">
    <ReportPrintControl backHref={backHref} title={`SwiftPress Enterprise Management & Performance Report — ${scope}`}/>
    <article className="staff-formal-report">
      <header className="staff-formal-cover">
        <p className="staff-formal-brand">{shopName}</p>
        <h1>Enterprise Management &amp; Performance Report</h1>
        <p className="staff-formal-classification">Internal Management Report</p>
        <dl className="staff-formal-metadata">
          <div><dt>Report Scope</dt><dd>{scope}</dd></div>
          <div><dt>Reporting Period</dt><dd>{period}</dd></div>
          <div><dt>Generated</dt><dd>{dateTime.format(new Date(report.report.generated_at))} (Asia/Manila)</dd></div>
          <div><dt>Prepared By</dt><dd>Super Admin</dd></div>
          <div><dt>Currency</dt><dd>Philippine Peso (PHP)</dd></div>
          {report.report.scope === 'all_branches'
            ? <div><dt>Branches Included</dt><dd>{report.branches.length}</dd></div>
            : <div><dt>Branch Address</dt><dd>{selectedBranch?.address ?? 'Not available'}</dd></div>}
        </dl>
      </header>

      <section className="staff-formal-summary" aria-labelledby="executive-summary"><h2 id="executive-summary">Executive Summary</h2>
        <p>For {period}, {report.report.scope === 'all_branches' ? `${shopName} across all branches` : scope} received <strong>{counted(report.kpis.orders_received, 'order')}</strong>, completed <strong>{counted(report.kpis.completed_orders, 'order')}</strong>, and recorded <strong>{financial(report, report.kpis.collected_revenue)}</strong> in collected revenue. {service ? `${service.service_display_name} had the highest service order volume. ` : 'No service orders were received. '}{report.report.scope === 'all_branches' && branch ? `${branch.branch_name} had the highest branch order volume. ` : ''}Customer activity comprised <strong>{counted(report.kpis.unique_registered_customers, 'unique registered customer')}</strong> and <strong>{counted(report.kpis.walk_in_customer_visits, 'Walk-In visit')}</strong>. At report generation, the Standard queue held <strong>{counted(report.kpis.current_standard_queue_count, 'order')}</strong>; inventory had <strong>{counted(report.kpis.low_stock_items, 'low-stock record')}</strong> and <strong>{counted(report.kpis.out_of_stock_items, 'out-of-stock record')}</strong>.</p>
      </section>

      {includeSection('introduction') && <Section number={1} title="Introduction and Report Purpose">
        <p>This report presents {shopName} operational performance, financial activity based on successful payments, service performance, branch performance where applicable, inventory and resource utilization, Standard queue performance, Tarpaulin production, and customer activity for {period}. It supports Super Admin management review of the selected reporting scope using authoritative {shopName} operational records.</p>
      </Section>}
      {includeSection('findings') && <Section number={2} title="Key Findings and Management Analysis">
        <ol className="staff-formal-findings">{findings(report).map((finding) => <li key={finding}>{finding}</li>)}</ol>
      </Section>}
      {includeSection('operations') && <Section number={3} title="Enterprise Operational Performance">
        <Table label="Operational performance" columns={['Selected-period measure', 'Value', 'Current status', 'Value']} rows={[
          ['Orders received', report.kpis.orders_received, 'Pending', status.pending],
          ['Confirmed orders', report.kpis.confirmed_orders, 'Confirmed', status.confirmed],
          ['Completed orders', report.kpis.completed_orders, 'Processing', status.processing],
          ['Released orders', report.kpis.released_orders, 'Ready for Claiming', status.ready_for_claiming],
          ['Total customers served', report.kpis.total_customers_served, 'Active orders', report.kpis.active_orders],
        ]}/>
        <p>Peak Manila ordering hour: {peakHour(report.order_operations.peak_ordering_hour)}. Unique registered customers: {counted(report.kpis.unique_registered_customers, 'customer')}. Walk-In visits: {counted(report.kpis.walk_in_customer_visits, 'visit')}.</p>
      </Section>}
      {includeSection('financial') && <Section number={4} title="Financial Performance">
        <Table label="Financial performance" columns={['Selected-period measure', 'Value', 'Payment or order type', 'Collected Revenue']} rows={[
          ['Total collected revenue', financial(report, report.revenue_payments.collected_revenue), 'Cash', financial(report, report.revenue_payments.by_payment_method.cash)],
          ['Successful payments', financialCount(report, report.revenue_payments.successful_payment_count), 'Counter GCash', financial(report, report.revenue_payments.by_payment_method.gcash_counter)],
          ['Average order/payment value', financial(report, report.revenue_payments.average_order_value), 'Online GCash', financial(report, report.revenue_payments.by_payment_method.gcash_online)],
          ['Registered-order revenue', financial(report, report.revenue_payments.by_order_type.registered), 'Walk-In-order revenue', financial(report, report.revenue_payments.by_order_type.walk_in)],
        ]}/>
        <p>Collected revenue includes successful {shopName} payments only, based on payment date.</p>
      </Section>}
      {includeSection('services') && <Section number={5} title="Service Performance">
        <Table label="Service performance summary" columns={['Service', 'Orders', 'Completed', 'Collected Revenue']} rows={report.service_performance.map((row) => [row.service_display_name, row.orders_received, row.completed_orders, financial(report, row.collected_revenue)])}/>
        <p>Detailed service volume, payment, and output data appears in Appendix B.</p>
      </Section>}
      {includeSection('branches') && <Section number={6} title="Branch Performance">
        <Table label="Branch performance summary" columns={['Branch', 'Status', 'Orders', 'Completed', 'Collected Revenue']} rows={report.branch_performance.map((row) => [row.branch_name, row.branch_is_active ? 'Active' : 'Inactive', row.orders_received, row.completed_orders, financial(report, row.collected_revenue)])}/>
        <p>Detailed branch metrics appear in Appendix C. Branch records include inactive and zero-activity branches where supplied by the reporting scope.</p>
      </Section>}
      {includeSection('inventory') && <Section number={7} title="Inventory & Resource Utilization">
        <Table label="Inventory and resource summary" columns={['Measure', 'Value']} rows={[
          ['Inventory records reported', report.inventory_status.length],
          ['Low-stock records', report.kpis.low_stock_items],
          ['Out-of-stock records', report.kpis.out_of_stock_items],
          ['Inventory transaction count', transactions],
          ['Branch-item records with movement', movements],
        ]}/>
        <p>Inventory quantities retain their own units. Detailed movements and current status appear in Appendices D and E.</p>
      </Section>}
      {includeSection('production') && <Section number={8} title="Queue & Production Performance">
        <h3>Standard Queue</h3>
        <Table label="Standard queue summary" columns={['Measure', 'Value']} rows={[
          ['Queue entries in selected period', report.queue_performance.queue_entries],
          ['Current Standard queue count', report.queue_performance.current_standard_queue_count],
          ['Average queue wait', duration(report.queue_performance.average_queue_wait_seconds)],
          ['Longest queue wait', duration(report.queue_performance.longest_queue_wait_seconds)],
          ['Average job duration', duration(report.queue_performance.average_job_duration_seconds)],
          ['Average confirmation-to-ready', duration(report.queue_performance.average_confirmation_to_ready_seconds)],
        ]}/>
        <h3>Tarpaulin Production</h3>
        <Table label="Tarpaulin production summary" columns={['Measure', 'Value']} rows={[
          ['Orders received', report.tarpaulin_production.orders_received],
          ['Completed', report.tarpaulin_production.completed_orders],
          ['Pieces received', report.tarpaulin_production.pieces_received],
          ['Area received', `${quantity.format(report.tarpaulin_production.square_feet_received)} sq ft`],
        ]}/>
        <p>Tarpaulin uses its separate production lane and is excluded from Standard queue figures. Per-branch detail appears in Appendices F and G.</p>
      </Section>}
      {includeSection('customers') && <Section number={9} title="Customer Activity">
        <Table label="Customer activity summary" columns={['Measure', 'Value']} rows={[
          ['Unique registered customers', report.customer_activity.unique_registered_customers],
          ['Walk-In visits', report.customer_activity.walk_in_customer_visits],
          ['Total customers served', report.customer_activity.total_customers_served],
          ['Registered orders', report.kpis.registered_orders],
          ['Walk-In orders', report.kpis.walk_in_orders],
        ]}/>
        <p>Walk-In visits and orders are aggregate order/session activity and do not identify unique physical persons. Detailed registered-customer activity appears in Appendix H.</p>
      </Section>}
      {includeSection('conclusion') && <Section number={10} title="Conclusion">
        <p>For {period}, the selected reporting scope received {counted(report.kpis.orders_received, 'order')}, completed {counted(report.kpis.completed_orders, 'order')}, and collected {financial(report, report.kpis.collected_revenue)}. At report generation, {orderStatus(status.processing, 'Processing')}, {orderStatus(status.ready_for_claiming, 'Ready for Claiming')}, and {orderStatus(report.kpis.current_standard_queue_count, 'in the Standard queue')}. The inventory snapshot showed {counted(report.kpis.low_stock_items, 'low-stock record')} and {counted(report.kpis.out_of_stock_items, 'out-of-stock record')}.{report.report.scope === 'all_branches' && branch ? ` ${branch.branch_name} recorded the highest branch order volume.` : ''}</p>
      </Section>}
      {includeSection('actions') && <Section number={11} title="Recommendations / Management Actions">
        <ol className="staff-formal-findings">{actions(report).map((action) => <li key={action}>{action}</li>)}</ol>
      </Section>}

      {includeAppendix('A') && <Appendix letter="A" title="Daily Sales">
        <Table label="Daily sales detail" columns={['Date', 'Orders received', 'Successful payments', 'Collected Revenue']} rows={report.daily_sales.map((row) => [formatDate(row.date), row.orders_received, financialCount(report, row.successful_payments), financial(report, row.collected_revenue)])} footer={['Selected-period total', dailyTotal.orders, financialCount(report, dailyTotal.payments), financial(report, dailyTotal.revenue)]}/>
      </Appendix>}
      {includeAppendix('B') && <Appendix letter="B" title="Service Detail">
        <h3>Volume and output</h3>
        <Table label="Service volume and output" columns={['Service', 'Orders', 'Share', 'Completed', 'Received output']} rows={report.service_performance.map((row) => [row.service_display_name, row.orders_received, `${quantity.format(row.percentage_of_orders)}%`, row.completed_orders, row.output_quantity === null ? 'Not available' : `${quantity.format(row.output_quantity)} ${row.output_unit}`])}/>
        <h3>Payments and revenue</h3>
        <Table label="Service payments and revenue" columns={['Service', 'Successful payments', 'Collected revenue', 'Average order value']} rows={report.service_performance.map((row) => [row.service_display_name, financialCount(report, row.successful_payments), financial(report, row.collected_revenue), financial(report, row.average_order_value)])}/>
      </Appendix>}
      {includeAppendix('C') && <Appendix letter="C" title="Branch Detail">
        <h3>Order activity</h3>
        <Table label="Branch order activity" columns={['Branch', 'Status', 'Orders', 'Confirmed', 'Completed']} rows={report.branch_performance.map((row) => [row.branch_name, row.branch_is_active ? 'Active' : 'Inactive', row.orders_received, row.confirmed_orders, row.completed_orders])}/>
        <h3>Customer and payment activity</h3>
        <Table label="Branch customer and payment activity" columns={['Branch', 'Registered', 'Walk-In', 'Payments', 'Revenue']} rows={report.branch_performance.map((row) => [row.branch_name, row.registered_orders, row.walk_in_orders, financialCount(report, row.successful_payments), financial(report, row.collected_revenue)])}/>
        <h3>Value and release</h3>
        <Table label="Branch value and release" columns={['Branch', 'Average order value', 'Released', 'Inventory transactions']} rows={report.branch_performance.map((row) => [row.branch_name, financial(report, row.average_order_value), row.released_orders, row.inventory_transaction_count])}/>
        <h3>Current snapshot</h3>
        <Table label="Branch current snapshot" columns={['Branch', 'Active orders', 'Standard queue', 'Low stock', 'Out of stock']} rows={report.branch_performance.map((row) => [row.branch_name, row.active_orders, row.current_standard_queue_count, row.low_stock_items, row.out_of_stock_items])}/>
      </Appendix>}
      {includeAppendix('D') && <Appendix letter="D" title="Inventory Movements">
        <h3>Item and unit reference</h3>
        <Table label="Inventory item and unit reference" columns={['Branch', 'Item / code', 'Category', 'Base unit', 'Reporting unit / conversion']} rows={report.resource_utilization.map((row) => [<>{row.branch_name}<small>{row.branch_id}</small></>, <>{row.item_display_name}<small>{row.item_code}</small></>, row.category, row.base_unit, row.reporting_unit ? `${row.reporting_unit} (${quantity.format(row.units_per_reporting_unit)} ${row.base_unit})` : `Not configured (${quantity.format(row.units_per_reporting_unit)} ${row.base_unit})`])}/>
        <h3>Movement in base units</h3>
        <Table label="Inventory movement in base units" columns={['Branch', 'Item', 'Restock', 'Adjustment', 'System Adjustment', 'Transfer Dispatch', 'Transfer Receipt', 'Transfer Return', 'Consumption', 'Net movement']} rows={report.resource_utilization.map((row) => [row.branch_name, row.item_display_name, `${quantity.format(row.manual_restock)} ${row.base_unit}`, `${quantity.format(row.manual_adjustment)} ${row.base_unit}`, `${quantity.format(row.system_adjustment)} ${row.base_unit}`, `${quantity.format(row.transfer_dispatch)} ${row.base_unit}`, `${quantity.format(row.transfer_receipt)} ${row.base_unit}`, `${quantity.format(row.transfer_return)} ${row.base_unit}`, `${quantity.format(row.automatic_consumption)} ${row.base_unit}`, `${quantity.format(row.net_movement)} ${row.base_unit}`])}/>
        <h3>Reporting-unit consumption and transactions</h3>
        <Table label="Inventory reporting units and transactions" columns={['Branch', 'Item', 'Reporting-unit consumption', 'Transactions']} rows={report.resource_utilization.map((row) => [row.branch_name, row.item_display_name, row.consumption_in_reporting_unit === null ? 'Not available' : `${quantity.format(row.consumption_in_reporting_unit)} ${row.reporting_unit ?? ''}`, row.transaction_count])}/>
      </Appendix>}
      {includeAppendix('E') && <Appendix letter="E" title="Inventory Status">
        <Table label="Inventory status detail" columns={['Branch', 'Item', 'Unit', 'On hand', 'Minimum', 'Status']} rows={report.inventory_status.map((row) => [row.branch_name, <>{row.item_display_name}<small>{row.item_code} · {row.category}</small></>, <>{row.base_unit}{row.reporting_unit ? <small>{row.reporting_unit}: {quantity.format(row.units_per_reporting_unit)} {row.base_unit}</small> : null}</>, quantity.format(row.quantity_on_hand), quantity.format(row.minimum_threshold), row.stock_status === 'out_of_stock' ? 'Out of Stock' : row.stock_status === 'low_stock' ? 'Low Stock' : 'In Stock'])}/>
      </Appendix>}
      {includeAppendix('F') && <Appendix letter="F" title="Standard Queue by Branch">
        <h3>Entries and current queue</h3>
        <Table label="Branch Standard queue volume" columns={['Branch', 'Queue entries', 'Current Standard queue']} rows={report.queue_performance.branches.map((row) => [row.branch_name, row.queue_entries, row.current_standard_queue_count])}/>
        <h3>Timing</h3>
        <Table label="Branch Standard queue timing" columns={['Branch', 'Average wait', 'Longest wait', 'Average job', 'Confirmation-to-ready']} rows={report.queue_performance.branches.map((row) => [row.branch_name, duration(row.average_queue_wait_seconds), duration(row.longest_queue_wait_seconds), duration(row.average_job_duration_seconds), duration(row.average_confirmation_to_ready_seconds)])}/>
      </Appendix>}
      {includeAppendix('G') && <Appendix letter="G" title="Tarpaulin Production by Branch">
        <Table label="Branch Tarpaulin production" columns={['Branch', 'Orders', 'Completed', 'Pieces', 'Area (sq ft)']} rows={report.tarpaulin_production.branches.map((row) => [row.branch_name, row.orders_received, row.completed_orders, row.pieces_received, quantity.format(row.square_feet_received)])}/>
      </Appendix>}
      {includeAppendix('H') && <Appendix letter="H" title="Registered Customer Activity">
        <Table label="Registered customer activity" columns={['Customer', 'Branch', 'Orders', 'Payments', 'Revenue', 'Last activity']} rows={report.customer_activity.registered_customers.map((row) => [row.customer_display_name, row.branch_name, row.orders_received, financialCount(report, row.successful_payments), financial(report, row.collected_revenue), dateTime.format(new Date(row.last_activity_at))])}/>
      </Appendix>}

      {selection.mode === 'full' && <CancelledOrders history={report.cancelledOrders ?? null} showBranch={report.report.scope === 'all_branches'} printMode/>}
      <aside className="staff-formal-notes" aria-labelledby="report-notes"><h2 id="report-notes">Report Notes</h2>
        <ul>
          <li>Current Snapshot values represent state at report generation and are not limited to the selected reporting period.</li>
          <li>Collected Revenue includes successful, nonexceptional payments on noncancelled orders, using original payment dates in Asia/Manila. Average Order Value uses noncancelled operational quotations.</li>
          <li>Walk-In activity represents order/session visits and does not identify unique physical persons.</li>
          <li>Material utilization is derived from inventory records and configured consumption rules, not physical printer-sensor measurements.</li>
          <li>Business-event dates use Asia/Manila calendar dates.</li>
          <li>Tarpaulin production is separate from Standard queue performance.</li>
          <li>Branch comparison may include active, inactive, and zero-activity branches where supplied by the report scope and history.</li>
          <li>Zero activity alone must not be described as poor performance.</li>
          <li><strong>Internal management report; not an accounting financial statement.</strong></li>
        </ul>
      </aside>
    </article>
  </div></main>
}

function CategoryReport({ shopName, report, backHref, categories }: {
  shopName: string; report: SuperAdminReport; backHref: string
  categories: Extract<SuperAdminReportCategorySelection, { mode: 'selected' }>['categories']
}) {
  const chosen = new Set(categories)
  const analysis = selectedReportAnalysis(categories, report, amount => financial(report, amount))
  const scope = report.report.scope === 'all_branches' ? 'All branches' : report.report.selected_branch_name ?? 'Selected branch'
  return <main className="staff-report-print px-4 py-8 sm:px-6"><div className="mx-auto max-w-5xl">
    <ReportPrintControl backHref={backHref} title={`SwiftPress Selected Report Categories — ${scope}`}/>
    <article className="staff-formal-report"><header className="staff-formal-cover">
      <p className="staff-formal-brand">{shopName}</p><h1>Selected Enterprise Report Categories</h1>
      <p className="staff-formal-classification">Internal Management Report</p>
      <dl className="staff-formal-metadata"><div><dt>Report Scope</dt><dd>{scope}</dd></div>
        <div><dt>Reporting Period</dt><dd>{formatDate(report.report.start_date)} – {formatDate(report.report.end_date)}</dd></div>
        <div><dt>Generated</dt><dd>{dateTime.format(new Date(report.report.generated_at))} (Asia/Manila)</dd></div>
        <div><dt>Prepared By</dt><dd>Super Admin</dd></div></dl></header>

      <section className="staff-formal-summary" aria-label="Executive Summary"><h2>EXECUTIVE SUMMARY</h2><p>{analysis.summary}</p></section>
      <Section number={1} title="INTRODUCTION AND REPORT PURPOSE"><p>{analysis.introduction}</p></Section>
      <Section number={2} title="KEY FINDINGS AND MANAGEMENT ANALYSIS">
        <ul className="staff-formal-findings">{analysis.findings.map((finding, index) => <li key={index}>{finding}</li>)}</ul>
      </Section>
      {superAdminReportCategories.filter(category => category.id !== 'full' && chosen.has(category.id)).map((category, index) =>
        <Section key={category.id} number={index + 3} title={category.title}>
          {category.id === 'registered-sales' || category.id === 'walk-in-sales' ? <>
            <p>Selected-period summary from validated order and successful-payment totals. No transaction detail is included.</p>
            <Table label={`${category.title} summary`} columns={['Orders received', 'Collected Revenue']} rows={[[
              category.id === 'registered-sales' ? report.kpis.registered_orders : report.kpis.walk_in_orders,
              financial(report, category.id === 'registered-sales' ? report.revenue_payments.by_order_type.registered : report.revenue_payments.by_order_type.walk_in),
            ]]}/></> : null}
          {category.id === 'branch-performance' ? <Table label="Branch performance" columns={['Branch', 'Orders received', 'Completed orders', 'Collected revenue']}
            rows={report.branch_performance.map(row => [row.branch_name, row.orders_received, row.completed_orders, financial(report, row.collected_revenue)])}/> : null}
          {category.id === 'service' ? <Table label="Service performance" columns={['Service', 'Orders received', 'Completed orders', 'Collected revenue']}
            rows={report.service_performance.map(row => [row.service_display_name, row.orders_received, row.completed_orders, financial(report, row.collected_revenue)])}/> : null}
          {category.id === 'inventory-status' ? <><p>Current snapshot at report generation; not limited to the selected period.</p>
            <Table label="Inventory status" columns={['Branch', 'Item', 'On hand', 'Minimum', 'Status']}
              rows={report.inventory_status.map(row => [row.branch_name, row.item_display_name, `${quantity.format(row.quantity_on_hand)} ${row.base_unit}`,
                `${quantity.format(row.minimum_threshold)} ${row.base_unit}`, row.stock_status.replaceAll('_', ' ')])}/></> : null}
          {category.id === 'inventory-movement' ? <Table label="Inventory movement" columns={['Branch', 'Item', 'Restock', 'Adjustment', 'System Adjustment', 'Transfer Dispatch', 'Transfer Receipt', 'Transfer Return', 'Consumption', 'Net movement']}
            rows={report.resource_utilization.map(row => [row.branch_name, row.item_display_name, quantity.format(row.manual_restock), quantity.format(row.manual_adjustment),
              quantity.format(row.system_adjustment), quantity.format(row.transfer_dispatch), quantity.format(row.transfer_receipt), quantity.format(row.transfer_return),
              quantity.format(row.automatic_consumption), quantity.format(row.net_movement)])}/> : null}
          {category.id === 'tarpaulin-production' ? <Table label="Tarpaulin production" columns={['Scope', 'Orders received', 'Completed orders', 'Pieces received', 'Square feet received']}
            rows={report.report.scope === 'all_branches' ? report.tarpaulin_production.branches.map(row =>
              [row.branch_name, row.orders_received, row.completed_orders, row.pieces_received, quantity.format(row.square_feet_received)])
              : [[scope, report.tarpaulin_production.orders_received, report.tarpaulin_production.completed_orders,
                report.tarpaulin_production.pieces_received, quantity.format(report.tarpaulin_production.square_feet_received)]]}/> : null}
        </Section>)}
      <aside className="staff-formal-notes"><p><strong>Internal management report; not an accounting financial statement.</strong></p></aside>
    </article>
  </div></main>
}

export default async function SuperAdminReportPrintPage({ searchParams }: { searchParams: SearchParams }) {
  const { shop_name: shopName } = await getPublicShopBranding()
  await requireSuperAdmin()
  const query = await searchParams
  const categoryRequest = query.mode === 'categories'
  const categories = categoryRequest && query.category !== undefined && query.section === undefined
    ? parseSuperAdminReportCategories(query.category) : { mode: 'invalid' as const }
  const selection = !categoryRequest && query.category === undefined
    ? parseSuperAdminReportSelection(query.mode, query.section) : { mode: 'invalid' as const }
  if ((categoryRequest ? categories.mode : selection.mode) === 'invalid') return <main className="mx-auto max-w-3xl px-4 py-8"><p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-4 text-red-800">Invalid report selection. Select a valid category or section.</p></main>
  let branch: string | null
  try { branch = normalizeBranch(query.branch) }
  catch { branch = null }
  const period = parsePrintableReportPeriod(query)
  if (!period || (query.branch !== undefined && branch === null && query.branch !== '')) return <main className="mx-auto max-w-3xl px-4 py-8" role="alert">
    <h1 className="text-2xl font-bold text-[#17365d]">Report unavailable</h1>
    <p className="mt-4">The reporting scope or period is invalid. Return to Reports and choose valid filters before printing.</p>
  </main>
  const report = await getSuperAdminReport(branch, period)
  const back = new URLSearchParams({ period: period.mode })
  if (branch) back.set('branch', branch)
  if (period.mode === 'custom') { back.set('from', period.startDate); back.set('to', period.endDate) }
  if (categoryRequest && categories.mode === 'selected') return <CategoryReport shopName={shopName} report={report}
    backHref={`/super-admin/reports?${back}`} categories={categories.categories}/>
  return <FormalReport shopName={shopName} report={report} backHref={`/super-admin/reports?${back}`} selection={selection}/>
}
