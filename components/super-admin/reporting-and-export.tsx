import Link from 'next/link'
import type { ReactNode } from 'react'

import type { ReportPeriod, SuperAdminReport } from '../../lib/super-admin/reporting-and-export'

const money = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const dateTime = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' })

function Section({ title, note, children }: { title: string; note?: string; children: ReactNode }) {
  return <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
    <div className="mb-4"><h2 className="text-lg font-bold text-[#17365d]">{title}</h2>{note && <p className="mt-1 text-sm text-slate-600">{note}</p>}</div>
    {children}
  </section>
}

function Table<T>({ rows, columns, empty }: { rows: T[]; columns: Array<{ label: string; render: (row: T) => ReactNode }>; empty: string }) {
  if (!rows.length) return <p className="rounded-lg bg-slate-50 p-4 text-sm text-slate-600">{empty}</p>
  return <div className="overflow-x-auto"><table className="min-w-full divide-y divide-slate-200 text-left text-sm">
    <thead className="bg-slate-50 text-slate-700"><tr>{columns.map((column) => <th key={column.label} scope="col" className="whitespace-nowrap px-3 py-3 font-semibold">{column.label}</th>)}</tr></thead>
    <tbody className="divide-y divide-slate-100">{rows.map((row, index) => <tr key={index}>{columns.map((column) => <td key={column.label} className="whitespace-nowrap px-3 py-3 text-slate-700">{column.render(row)}</td>)}</tr>)}</tbody>
  </table></div>
}

function Metric({ label, value, context }: { label: string; value: ReactNode; context: string }) {
  return <div className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm"><p className="text-sm text-slate-600">{label}</p><p className="mt-2 text-2xl font-bold text-[#17365d]">{value}</p><p className="mt-1 text-xs text-slate-500">{context}</p></div>
}

function status(value: 'out_of_stock' | 'low_stock' | 'in_stock') {
  return value === 'out_of_stock' ? 'Out of Stock' : value === 'low_stock' ? 'Low Stock' : 'In Stock'
}

function exportHref(dataset: string, report: SuperAdminReport) {
  const params = new URLSearchParams({ dataset, from: report.report.start_date, to: report.report.end_date })
  if (report.report.selected_branch_id) params.set('branch', report.report.selected_branch_id)
  return `/super-admin/reports/export?${params}`
}

export function ReportingAndExport({ report, period, printMode = false }: { report: SuperAdminReport; period: ReportPeriod; printMode?: boolean }) {
  const scope = report.report.selected_branch_name ?? 'All branches'
  const scopeQuery = report.report.selected_branch_id ?? ''
  const periodQuery = new URLSearchParams({ period: period.mode })
  if (scopeQuery) periodQuery.set('branch', scopeQuery)
  if (period.mode === 'custom') { periodQuery.set('from', period.startDate); periodQuery.set('to', period.endDate) }
  const k = report.kpis
  return <div className={printMode ? 'space-y-6' : 'mx-auto max-w-7xl space-y-6 px-4 py-8 sm:px-8'}>
    {!printMode && <header><h1 className="text-3xl font-extrabold text-[#17365d]">Reporting &amp; Export</h1>
      <p className="mt-2 text-sm text-slate-600">Reports are derived from authoritative SwiftPress operational records. Business dates use Asia/Manila.</p></header>}
    {!printMode && <section aria-label="Report controls" className="space-y-4 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="grid gap-4 md:grid-cols-2">
        <form action="/super-admin/reports" className="space-y-2"><label htmlFor="report-branch" className="block text-sm font-semibold text-slate-700">Branch scope</label>
          <input type="hidden" name="period" value={period.mode}/>{period.mode === 'custom' && <><input type="hidden" name="from" value={period.startDate}/><input type="hidden" name="to" value={period.endDate}/></>}
          <div className="flex gap-2"><select id="report-branch" name="branch" defaultValue={scopeQuery} className="min-h-11 min-w-0 flex-1 rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">
            <option value="">All branches</option>{report.branches.map((branch) => <option key={branch.id} value={branch.id}>{branch.name} ({branch.is_active ? 'Active' : 'Inactive'})</option>)}
          </select><button type="submit" className="min-h-11 rounded-lg bg-[#17365d] px-4 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Apply</button></div></form>
        <form action="/super-admin/reports" className="space-y-2"><label htmlFor="report-period" className="block text-sm font-semibold text-slate-700">Reporting period</label>
          {scopeQuery && <input type="hidden" name="branch" value={scopeQuery}/>}
          <input type="hidden" name="from" value={period.startDate}/><input type="hidden" name="to" value={period.endDate}/>
          <div className="flex gap-2"><select id="report-period" name="period" defaultValue={period.mode} className="min-h-11 min-w-0 flex-1 rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">
            <option value="day">Current Day</option><option value="week">Current Week</option><option value="month">Current Calendar Month</option><option value="custom">Custom Range</option>
          </select><button type="submit" className="min-h-11 rounded-lg bg-[#17365d] px-4 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Apply</button></div></form>
      </div>
      <form action="/super-admin/reports" className="grid gap-3 sm:grid-cols-[1fr_1fr_auto] sm:items-end">
        <input type="hidden" name="period" value="custom"/>{scopeQuery && <input type="hidden" name="branch" value={scopeQuery}/>}
        <div><label htmlFor="report-from" className="block text-sm font-semibold text-slate-700">Custom range from</label><input id="report-from" type="date" name="from" required defaultValue={period.mode === 'custom' ? period.startDate : ''} className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700"/></div>
        <div><label htmlFor="report-to" className="block text-sm font-semibold text-slate-700">Custom range to</label><input id="report-to" type="date" name="to" required defaultValue={period.mode === 'custom' ? period.endDate : ''} className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700"/></div>
        <button type="submit" className="min-h-11 rounded-lg bg-[#17365d] px-4 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Use range</button>
      </form>
      <div className="flex flex-wrap items-center gap-3 border-t border-slate-200 pt-4">
        <Link href={`/super-admin/reports/print?${periodQuery}`} className="inline-flex min-h-11 items-center rounded-lg bg-[#17365d] px-4 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Print / Save as PDF</Link>
        <label htmlFor="csv-dataset" className="text-sm font-semibold text-slate-700">CSV dataset</label>
        <form action="/super-admin/reports/export" className="flex flex-wrap gap-2"><input type="hidden" name="from" value={period.startDate}/><input type="hidden" name="to" value={period.endDate}/>{scopeQuery && <input type="hidden" name="branch" value={scopeQuery}/>}
          <select id="csv-dataset" name="dataset" className="min-h-11 rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">
            {['daily-sales','service-performance','branch-performance','inventory-status','inventory-movement','queue-performance','tarpaulin-production','customer-activity'].map((dataset) => <option key={dataset} value={dataset}>{dataset.replaceAll('-', ' ')}</option>)}
          </select><button type="submit" className="min-h-11 rounded-lg border border-[#17365d] px-4 font-semibold text-[#17365d] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Download CSV</button></form>
      </div>
    </section>}
    <p className="text-sm text-slate-600"><strong>Scope:</strong> {scope} · <strong>Selected period:</strong> {period.startDate} to {period.endDate} · <strong>Generated:</strong> {dateTime.format(new Date(report.report.generated_at))}</p>
    <section aria-label="Overview and key metrics"><h2 className="mb-3 text-lg font-bold text-[#17365d]">Overview / Key Metrics</h2><div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
      <Metric label="Orders Received" value={quantity.format(k.orders_received)} context="Selected period"/><Metric label="Completed Orders" value={quantity.format(k.completed_orders)} context="Selected period"/>
      <Metric label="Collected Revenue" value={money.format(k.collected_revenue)} context="Successful payments in selected period"/>
      <Metric label="Customers Served" value={quantity.format(k.total_customers_served)} context="Registered customers plus Walk-In visits in selected period"/>
      <Metric label="Current Standard Queue" value={quantity.format(k.current_standard_queue_count)} context="Current snapshot"/>
      <Metric label="Low Stock" value={quantity.format(k.low_stock_items)} context="Current snapshot"/>
    </div></section>
    <div className="grid gap-6 lg:grid-cols-2">
      <Section title="Order & Customer Activity" note="Selected period counts; current status is a current snapshot.">
        <dl className="grid grid-cols-2 gap-3 text-sm"><div><dt>Confirmed</dt><dd className="font-bold">{k.confirmed_orders}</dd></div><div><dt>Released</dt><dd className="font-bold">{k.released_orders}</dd></div><div><dt>Registered orders</dt><dd className="font-bold">{k.registered_orders}</dd></div><div><dt>Walk-In visits/orders</dt><dd className="font-bold">{k.walk_in_customer_visits}</dd></div><div><dt>Unique registered customers</dt><dd className="font-bold">{k.unique_registered_customers}</dd></div><div><dt>Peak Manila order hour</dt><dd className="font-bold">{report.order_operations.peak_ordering_hour === null ? 'No orders' : `${report.order_operations.peak_ordering_hour}:00`}</dd></div></dl>
        <p className="mt-3 text-sm text-slate-600">Current status: {Object.entries(report.order_operations.current_status_counts).map(([key, value]) => `${key.replaceAll('_',' ')} ${value}`).join(' · ')}</p>
      </Section>
      <Section title="Revenue & Payments" note="Successful payments by paid date in the selected period.">
        <dl className="grid grid-cols-2 gap-3 text-sm"><div><dt>Successful payments</dt><dd className="font-bold">{k.successful_payment_count}</dd></div><div><dt>Average payment value</dt><dd className="font-bold">{money.format(k.average_order_value)}</dd></div>
          <div><dt>Cash</dt><dd className="font-bold">{money.format(report.revenue_payments.by_payment_method.cash)}</dd></div><div><dt>GCash Counter</dt><dd className="font-bold">{money.format(report.revenue_payments.by_payment_method.gcash_counter)}</dd></div>
          <div><dt>GCash Online</dt><dd className="font-bold">{money.format(report.revenue_payments.by_payment_method.gcash_online)}</dd></div><div><dt>Registered / Walk-In</dt><dd className="font-bold">{money.format(report.revenue_payments.by_order_type.registered)} / {money.format(report.revenue_payments.by_order_type.walk_in)}</dd></div></dl>
      </Section>
    </div>
    <Section title="Daily Sales" note="One row per Manila calendar date in the selected period."><Table rows={report.daily_sales} empty="No dates in this period." columns={[
      { label: 'Date', render: (r) => r.date },{ label: 'Orders received', render: (r) => r.orders_received },{ label: 'Successful payments', render: (r) => r.successful_payments },{ label: 'Collected revenue', render: (r) => money.format(r.collected_revenue) },
    ]}/></Section>
    <Section title="Service Performance" note="All five approved services; selected period."><Table rows={report.service_performance} empty="No service data." columns={[
      { label: 'Service', render: (r) => r.service_display_name },{ label: 'Orders', render: (r) => r.orders_received },{ label: 'Share', render: (r) => `${r.percentage_of_orders}%` },{ label: 'Completed', render: (r) => r.completed_orders },{ label: 'Payments', render: (r) => r.successful_payments },{ label: 'Revenue', render: (r) => money.format(r.collected_revenue) },{ label: 'Average value', render: (r) => money.format(r.average_order_value) },{ label: 'Output', render: (r) => r.output_quantity === null ? 'Unavailable' : `${quantity.format(r.output_quantity)} ${r.output_unit}` },
    ]}/></Section>
    <Section title="Branch Performance" note="Includes active and inactive branches, including zero activity branches."><Table rows={report.branch_performance} empty="No branches available." columns={[
      { label: 'Branch', render: (r) => r.branch_name },{ label: 'Status', render: (r) => r.branch_is_active ? 'Active' : 'Inactive' },{ label: 'Orders', render: (r) => r.orders_received },{ label: 'Confirmed', render: (r) => r.confirmed_orders },{ label: 'Completed', render: (r) => r.completed_orders },{ label: 'Revenue', render: (r) => money.format(r.collected_revenue) },{ label: 'Released', render: (r) => r.released_orders },{ label: 'Inventory transactions', render: (r) => r.inventory_transaction_count },{ label: 'Current queue', render: (r) => r.current_standard_queue_count },
    ]}/></Section>
    <Section title="Inventory Status" note="Current snapshot of active items; quantities retain each item’s own unit."><Table rows={report.inventory_status} empty="No active inventory items for this scope." columns={[
      { label: 'Branch', render: (r) => r.branch_name },{ label: 'Item', render: (r) => r.item_display_name },{ label: 'On hand', render: (r) => `${quantity.format(r.quantity_on_hand)} ${r.base_unit}` },{ label: 'Minimum', render: (r) => `${quantity.format(r.minimum_threshold)} ${r.base_unit}` },{ label: 'Status', render: (r) => status(r.stock_status) },
    ]}/></Section>
    <Section title="Inventory Movement / Resource Utilization" note="Selected period, recorded transactions only. Consumption is not a sensor measurement."><Table rows={report.resource_utilization} empty="No inventory transactions in this period." columns={[
      { label: 'Branch', render: (r) => r.branch_name },{ label: 'Item', render: (r) => r.item_display_name },{ label: 'Restock', render: (r) => `${quantity.format(r.manual_restock)} ${r.base_unit}` },{ label: 'Adjustment', render: (r) => `${quantity.format(r.manual_adjustment)} ${r.base_unit}` },{ label: 'Automatic consumption', render: (r) => `${quantity.format(r.automatic_consumption)} ${r.base_unit}` },{ label: 'Reporting unit', render: (r) => r.consumption_in_reporting_unit === null ? '—' : `${quantity.format(r.consumption_in_reporting_unit)} ${r.reporting_unit}` },{ label: 'Net', render: (r) => `${quantity.format(r.net_movement)} ${r.base_unit}` },{ label: 'Transactions', render: (r) => r.transaction_count },
    ]}/></Section>
    <div className="grid gap-6 lg:grid-cols-2">
      <Section title="Standard Queue Performance" note="Standard lane only; selected period, except current queue snapshot.">
        <p className="text-sm">Entries: <strong>{report.queue_performance.queue_entries}</strong> · Current: <strong>{report.queue_performance.current_standard_queue_count}</strong></p>
        <p className="mt-2 text-sm">Average wait: {report.queue_performance.average_queue_wait_seconds ?? 'Unavailable'} seconds · Longest wait: {report.queue_performance.longest_queue_wait_seconds ?? 'Unavailable'} seconds</p>
        <p className="mt-2 text-sm">Average job: {report.queue_performance.average_job_duration_seconds ?? 'Unavailable'} seconds · Confirmation to ready: {report.queue_performance.average_confirmation_to_ready_seconds ?? 'Unavailable'} seconds</p>
        <Table rows={report.queue_performance.branches} empty="No Standard queue entries in this period." columns={[{ label: 'Branch', render: (r) => r.branch_name },{ label: 'Entries', render: (r) => r.queue_entries },{ label: 'Average wait (s)', render: (r) => r.average_queue_wait_seconds ?? '—' }]}/>
      </Section>
      <Section title="Tarpaulin Production" note="Separate from Standard queue performance; selected period.">
        <p className="text-sm">Orders: <strong>{report.tarpaulin_production.orders_received}</strong> · Completed: <strong>{report.tarpaulin_production.completed_orders}</strong> · Pieces: <strong>{report.tarpaulin_production.pieces_received}</strong> · Area: <strong>{quantity.format(report.tarpaulin_production.square_feet_received)} sq ft</strong></p>
        <Table rows={report.tarpaulin_production.branches} empty="No Tarpaulin production in this period." columns={[{ label: 'Branch', render: (r) => r.branch_name },{ label: 'Orders', render: (r) => r.orders_received },{ label: 'Pieces', render: (r) => r.pieces_received },{ label: 'Area (sq ft)', render: (r) => quantity.format(r.square_feet_received) }]}/>
      </Section>
    </div>
    <Section title="Registered Customer Activity" note="Selected period. Walk-In visits are aggregate orders, not unique physical people."><Table rows={report.customer_activity.registered_customers} empty="No registered customer activity in this period." columns={[
      { label: 'Customer', render: (r) => r.customer_display_name },{ label: 'Branch', render: (r) => r.branch_name },{ label: 'Orders', render: (r) => r.orders_received },{ label: 'Payments', render: (r) => r.successful_payments },{ label: 'Revenue', render: (r) => money.format(r.collected_revenue) },{ label: 'Last activity', render: (r) => dateTime.format(new Date(r.last_activity_at)) },
    ]}/></Section>
    {!printMode && <p className="text-xs text-slate-500">Download: {['daily-sales','service-performance','branch-performance','inventory-status','inventory-movement','queue-performance','tarpaulin-production','customer-activity'].map((dataset, index) => <span key={dataset}>{index > 0 ? ' · ' : ''}<Link className="underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700" href={exportHref(dataset, report)}>{dataset.replaceAll('-', ' ')}</Link></span>)}</p>}
  </div>
}
