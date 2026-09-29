import Link from 'next/link'

import { getSuperAdminReport, normalizeBranch, normalizeReportPeriod } from '../../lib/super-admin/reporting-and-export'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

const number = new Intl.NumberFormat('en-PH')
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const currency = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
const businessDate = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', year: 'numeric', month: 'long', day: 'numeric' })
const businessDateTime = new Intl.DateTimeFormat('en-PH', {
  timeZone: 'Asia/Manila', year: 'numeric', month: 'long', day: 'numeric', hour: 'numeric', minute: '2-digit',
})

function formatDate(value: string) {
  return businessDate.format(new Date(`${value}T12:00:00+08:00`))
}

function formatDuration(seconds: number | null) {
  if (seconds === null) return 'Not available'
  if (seconds < 60) return `${number.format(Math.round(seconds))} sec`
  const minutes = Math.round(seconds / 60)
  if (minutes < 60) return `${number.format(minutes)} min`
  return `${number.format(Math.floor(minutes / 60))} hr ${minutes % 60} min`
}

function formatPeakHour(hour: number | null) {
  if (hour === null) return 'No orders in selected period'
  const label = (value: number) => `${value % 12 || 12} ${value < 12 ? 'AM' : 'PM'}`
  return `${label(hour)}–${label((hour + 1) % 24)}`
}

function Summary({ items }: { items: Array<[string, string]> }) {
  return <dl className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
    {items.map(([label, value]) => <div key={label} className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
      <dt className="text-sm font-semibold text-slate-600">{label}</dt>
      <dd className="mt-2 text-xl font-bold text-[#17365d]">{value}</dd>
    </div>)}
  </dl>
}

const sectionClass = 'mt-8 space-y-4'
const tableClass = 'min-w-full divide-y divide-slate-200 text-left text-sm'
const cellClass = 'whitespace-nowrap px-4 py-3'

export default async function SuperAdminPage({ searchParams }: { searchParams: SearchParams }) {
  const query = await searchParams
  let branch: string | null
  let period: ReturnType<typeof normalizeReportPeriod>
  try {
    if (Object.keys(query).some((key) => key !== 'branch' && key !== 'period')) {
      throw new Error('Only branch and period filters are supported on the dashboard.')
    }
    if (query.period === 'custom') throw new Error('Custom date ranges are available under Detailed Reporting.')
    branch = normalizeBranch(query.branch)
    period = normalizeReportPeriod(query)
    if (period.mode === 'custom') throw new Error('Custom date ranges are available under Detailed Reporting.')
  } catch (error) {
    return <main className="mx-auto max-w-3xl px-4 py-8 sm:px-8">
      <h1 className="text-2xl font-bold text-[#17365d]">Dashboard</h1>
      <p role="alert" className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-red-800">
        {error instanceof Error ? error.message : 'Invalid dashboard filters.'}
      </p>
      <Link href="/super-admin" className="mt-4 inline-flex min-h-11 items-center rounded-lg bg-[#17365d] px-4 text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Return to dashboard</Link>
    </main>
  }

  const report = await getSuperAdminReport(branch, period)
  const selectedBranch = report.report.selected_branch_id
  const reportParams = new URLSearchParams({ period: period.mode })
  if (selectedBranch) reportParams.set('branch', selectedBranch)
  const inventoryExceptions = report.inventory_status.filter((row) => row.stock_status !== 'in_stock')
  const kpis = report.kpis
  const operations = report.order_operations
  const revenue = report.revenue_payments
  const queue = report.queue_performance
  const tarpaulin = report.tarpaulin_production
  const customers = report.customer_activity

  return <main className="mx-auto max-w-7xl space-y-8 p-5 sm:p-8">
    <header>
      <h1 className="text-2xl font-bold text-[#17365d]">Dashboard</h1>
      <p className="mt-2 text-slate-600">SwiftPress consolidated management overview</p>
      <dl className="mt-4 grid gap-2 text-sm text-slate-700 sm:grid-cols-2">
        <div><dt className="inline font-semibold">Scope: </dt><dd className="inline">{report.report.selected_branch_name ?? 'All branches'}</dd></div>
        <div><dt className="inline font-semibold">Selected period: </dt><dd className="inline">{formatDate(report.report.start_date)} to {formatDate(report.report.end_date)}</dd></div>
        <div><dt className="inline font-semibold">Generated: </dt><dd className="inline">{businessDateTime.format(new Date(report.report.generated_at))}</dd></div>
        <div><dt className="inline font-semibold">Timezone: </dt><dd className="inline">Asia/Manila</dd></div>
      </dl>
    </header>

    <div className="grid gap-4 sm:grid-cols-2">
      <form method="get" action="/super-admin" className="space-y-2 rounded-xl border border-slate-200 bg-white p-4">
        <label htmlFor="dashboard-branch" className="block font-semibold text-slate-700">Branch scope</label>
        <select id="dashboard-branch" name="branch" defaultValue={selectedBranch ?? ''} className="min-h-11 w-full rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">
          <option value="">All branches</option>
          {report.branches.map((item) => <option key={item.id} value={item.id}>{item.name} ({item.is_active ? 'Active' : 'Inactive'})</option>)}
        </select>
        <input type="hidden" name="period" value={period.mode} />
        <button type="submit" className="min-h-11 rounded-lg bg-[#17365d] px-4 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Apply branch</button>
      </form>
      <form method="get" action="/super-admin" className="space-y-2 rounded-xl border border-slate-200 bg-white p-4">
        <label htmlFor="dashboard-period" className="block font-semibold text-slate-700">Reporting period</label>
        <select id="dashboard-period" name="period" defaultValue={period.mode} className="min-h-11 w-full rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">
          <option value="day">Current Day</option>
          <option value="week">Current Week</option>
          <option value="month">Current Calendar Month</option>
        </select>
        {selectedBranch && <input type="hidden" name="branch" value={selectedBranch} />}
        <button type="submit" className="min-h-11 rounded-lg bg-[#17365d] px-4 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Apply period</button>
      </form>
    </div>

    <section className={sectionClass} aria-labelledby="enterprise-heading">
      <h2 id="enterprise-heading" className="text-xl font-bold text-[#17365d]">Enterprise KPI Overview</h2>
      <Summary items={[
        ['Branches', number.format(kpis.branch_count)], ['Active Branches', number.format(kpis.active_branch_count)],
        ['Orders Received', number.format(kpis.orders_received)], ['Completed Orders', number.format(kpis.completed_orders)],
        ['Collected Revenue', currency.format(kpis.collected_revenue)], ['Customers Served', number.format(kpis.total_customers_served)],
        ['Current Standard Queue', number.format(kpis.current_standard_queue_count)],
        ['Inventory Exceptions', number.format(kpis.low_stock_items + kpis.out_of_stock_items)],
      ]} />
      <p className="text-sm text-slate-600">Low Stock: {number.format(kpis.low_stock_items)} · Out of Stock: {number.format(kpis.out_of_stock_items)}</p>
    </section>

    <section className={sectionClass} aria-labelledby="operations-heading">
      <h2 id="operations-heading" className="text-xl font-bold text-[#17365d]">Operational Overview</h2>
      <h3 className="font-semibold text-slate-700">Selected-period values</h3>
      <Summary items={[
        ['Confirmed Orders', number.format(kpis.confirmed_orders)], ['Registered Orders', number.format(kpis.registered_orders)],
        ['Walk-In Orders', number.format(kpis.walk_in_orders)], ['Released Orders', number.format(kpis.released_orders)],
        ['Peak Ordering Hour', formatPeakHour(operations.peak_ordering_hour)],
      ]} />
      <h3 className="font-semibold text-slate-700">Current snapshot</h3>
      <Summary items={[
        ['Pending', number.format(operations.current_status_counts.pending)], ['Confirmed', number.format(operations.current_status_counts.confirmed)],
        ['Processing', number.format(operations.current_status_counts.processing)], ['Ready for Claiming', number.format(operations.current_status_counts.ready_for_claiming)],
        ['Completed', number.format(operations.current_status_counts.completed)], ['Active Orders', number.format(kpis.active_orders)],
      ]} />
    </section>

    <section className={sectionClass} aria-labelledby="revenue-heading">
      <h2 id="revenue-heading" className="text-xl font-bold text-[#17365d]">Revenue &amp; Payments</h2>
      <Summary items={[
        ['Collected Revenue', currency.format(revenue.collected_revenue)], ['Successful Payments', number.format(revenue.successful_payment_count)],
        ['Average Payment Value', currency.format(revenue.average_order_value)], ['Cash Revenue', currency.format(revenue.by_payment_method.cash)],
        ['Counter GCash Revenue', currency.format(revenue.by_payment_method.gcash_counter)], ['Online GCash Revenue', currency.format(revenue.by_payment_method.gcash_online)],
        ['Registered-order Revenue', currency.format(revenue.by_order_type.registered)], ['Walk-In-order Revenue', currency.format(revenue.by_order_type.walk_in)],
      ]} />
    </section>

    <section className={sectionClass} aria-labelledby="services-heading">
      <h2 id="services-heading" className="text-xl font-bold text-[#17365d]">Service Performance</h2>
      <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white"><table className={tableClass}>
        <thead className="bg-slate-50"><tr>{['Service', 'Orders', 'Completed', 'Share', 'Collected Revenue'].map((label) => <th key={label} scope="col" className={cellClass}>{label}</th>)}</tr></thead>
        <tbody className="divide-y divide-slate-200">{report.service_performance.map((row) => <tr key={row.service_code}>
          <td className={cellClass}>{row.service_display_name}</td><td className={cellClass}>{number.format(row.orders_received)}</td>
          <td className={cellClass}>{number.format(row.completed_orders)}</td><td className={cellClass}>{number.format(row.percentage_of_orders)}%</td>
          <td className={cellClass}>{currency.format(row.collected_revenue)}</td>
        </tr>)}</tbody>
      </table></div>
    </section>

    <section className={sectionClass} aria-labelledby="branches-heading">
      <h2 id="branches-heading" className="text-xl font-bold text-[#17365d]">Branch Performance</h2>
      <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white"><table className={tableClass}>
        <thead className="bg-slate-50"><tr>{['Branch', 'Status', 'Orders', 'Completed', 'Collected Revenue', 'Current Standard Queue', 'Inventory Exceptions'].map((label) => <th key={label} scope="col" className={cellClass}>{label}</th>)}</tr></thead>
        <tbody className="divide-y divide-slate-200">{report.branch_performance.map((row) => <tr key={row.branch_id}>
          <td className={cellClass}>{row.branch_name}</td><td className={cellClass}>{row.branch_is_active ? 'Active' : 'Inactive'}</td>
          <td className={cellClass}>{number.format(row.orders_received)}</td><td className={cellClass}>{number.format(row.completed_orders)}</td>
          <td className={cellClass}>{currency.format(row.collected_revenue)}</td><td className={cellClass}>{number.format(row.current_standard_queue_count)}</td>
          <td className={cellClass}>{number.format(row.low_stock_items + row.out_of_stock_items)}</td>
        </tr>)}</tbody>
      </table></div>
    </section>

    <section className={sectionClass} aria-labelledby="inventory-heading">
      <h2 id="inventory-heading" className="text-xl font-bold text-[#17365d]">Inventory Exceptions</h2>
      {inventoryExceptions.length === 0 ? <p>No current low-stock or out-of-stock records for this scope.</p> :
        <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white"><table className={tableClass}>
          <thead className="bg-slate-50"><tr>{['Branch', 'Item', 'On Hand', 'Minimum', 'Status'].map((label) => <th key={label} scope="col" className={cellClass}>{label}</th>)}</tr></thead>
          <tbody className="divide-y divide-slate-200">{inventoryExceptions.map((row) => <tr key={`${row.branch_id}:${row.item_code}`}>
            <td className={cellClass}>{row.branch_name}</td><td className={cellClass}>{row.item_display_name}</td>
            <td className={cellClass}>{quantity.format(row.quantity_on_hand)} {row.base_unit}</td>
            <td className={cellClass}>{quantity.format(row.minimum_threshold)} {row.base_unit}</td>
            <td className={cellClass}>{row.stock_status === 'low_stock' ? 'Low Stock' : 'Out of Stock'}</td>
          </tr>)}</tbody>
        </table></div>}
      <Link href="/super-admin/inventory" className="inline-block font-semibold text-teal-700 underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Inventory Administration</Link>
    </section>

    <section className={sectionClass} aria-labelledby="queue-heading">
      <h2 id="queue-heading" className="text-xl font-bold text-[#17365d]">Standard Queue</h2>
      <Summary items={[
        ['Queue Entries in Period', number.format(queue.queue_entries)], ['Current Standard Queue', number.format(queue.current_standard_queue_count)],
        ['Average Queue Wait', formatDuration(queue.average_queue_wait_seconds)], ['Longest Queue Wait', formatDuration(queue.longest_queue_wait_seconds)],
        ['Average Job Duration', formatDuration(queue.average_job_duration_seconds)],
        ['Average Confirmation-to-Ready', formatDuration(queue.average_confirmation_to_ready_seconds)],
      ]} />
      {queue.branches.length > 0 && <>
        <h3 className="font-semibold text-slate-700">Branches with Standard Queue activity in the selected period</h3>
        <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white"><table className={tableClass}>
          <thead className="bg-slate-50"><tr>{['Branch', 'Entries', 'Current Standard Queue', 'Average Wait'].map((label) => <th key={label} scope="col" className={cellClass}>{label}</th>)}</tr></thead>
          <tbody className="divide-y divide-slate-200">{queue.branches.map((row) => <tr key={row.branch_id}>
            <td className={cellClass}>{row.branch_name}</td><td className={cellClass}>{number.format(row.queue_entries)}</td>
            <td className={cellClass}>{number.format(row.current_standard_queue_count)}</td><td className={cellClass}>{formatDuration(row.average_queue_wait_seconds)}</td>
          </tr>)}</tbody>
        </table></div>
      </>}
    </section>

    <section className={sectionClass} aria-labelledby="tarpaulin-heading">
      <h2 id="tarpaulin-heading" className="text-xl font-bold text-[#17365d]">Tarpaulin Production</h2>
      <Summary items={[
        ['Orders Received', number.format(tarpaulin.orders_received)], ['Completed Orders', number.format(tarpaulin.completed_orders)],
        ['Pieces Received', number.format(tarpaulin.pieces_received)], ['Area Received', `${number.format(tarpaulin.square_feet_received)} sq ft`],
      ]} />
      <p className="text-sm text-slate-600">Tarpaulin production uses its separate production lane and is not part of Standard Queue performance.</p>
    </section>

    <section className={sectionClass} aria-labelledby="customers-heading">
      <h2 id="customers-heading" className="text-xl font-bold text-[#17365d]">Customer Activity</h2>
      <Summary items={[
        ['Unique Registered Customers', number.format(customers.unique_registered_customers)],
        ['Walk-In Visits', number.format(customers.walk_in_customer_visits)], ['Total Customers Served', number.format(customers.total_customers_served)],
        ['Registered Orders', number.format(kpis.registered_orders)], ['Walk-In Orders', number.format(kpis.walk_in_orders)],
      ]} />
      <p className="text-sm text-slate-600">Walk-In visits represent order/session activity and are not unique physical individuals.</p>
    </section>

    <section className={sectionClass} aria-labelledby="modules-heading">
      <h2 id="modules-heading" className="text-xl font-bold text-[#17365d]">Management Modules</h2>
      <nav aria-label="Dashboard drill-through" className="flex flex-wrap gap-x-6 gap-y-3">
        {[
          { href: `/super-admin/reports?${reportParams.toString()}`, label: 'Detailed Reporting' },
          { href: '/super-admin/inventory', label: 'Inventory Administration' },
          { href: '/super-admin/branches', label: 'Branch Management' },
          { href: '/super-admin/staff', label: 'Staff Management' },
          { href: '/super-admin/configuration', label: 'Global Configuration' },
        ].map((item) => <Link key={item.href} href={item.href} className="font-semibold text-teal-700 underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">{item.label}</Link>)}
      </nav>
    </section>

    <p className="border-t border-slate-200 pt-5 text-sm text-slate-600">
      Business dates use Asia/Manila. Selected-period data covers orders, successful payments and revenue, service and branch activity, queue-entry history, and Tarpaulin production. Current snapshots cover order statuses, active orders, the Standard Queue, and inventory status. Revenue includes successful payments only. Walk-In visits represent order/session activity, not unique physical persons.
    </p>
  </main>
}
