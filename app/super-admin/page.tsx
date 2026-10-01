import Link from 'next/link'

import { getBranchManagement } from '../../lib/super-admin/branch-management'
import { getSuperAdminReport, normalizeBranch, normalizeReportPeriod } from '../../lib/super-admin/reporting-and-export'

type SearchParams = Promise<Record<string, string | string[] | undefined>>
type IconName = 'branch' | 'check' | 'pause' | 'staff' | 'warning' | 'orders' | 'customers' | 'payment' | 'completed' | 'reports' | 'inventory' | 'settings' | 'arrow'

const number = new Intl.NumberFormat('en-PH')
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const currency = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP', maximumFractionDigits: 0 })
const businessDate = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', year: 'numeric', month: 'short', day: 'numeric' })

function formatDate(value: string) {
  return businessDate.format(new Date(`${value}T12:00:00+08:00`))
}

function Icon({ name, className = 'size-5' }: { name: IconName; className?: string }) {
  const paths: Record<IconName, React.ReactNode> = {
    branch: <><path d="M4 21V7l8-4 8 4v14M8 10h.01M12 10h.01M16 10h.01M8 14h.01M12 14h.01M16 14h.01M9 21v-3h6v3"/></>,
    check: <><circle cx="12" cy="12" r="9"/><path d="m8 12 2.5 2.5L16.5 9"/></>,
    pause: <><circle cx="12" cy="12" r="9"/><path d="M10 9v6M14 9v6"/></>,
    staff: <><circle cx="9" cy="8" r="3"/><path d="M3 20c0-4 2-6 6-6s6 2 6 6M16 4v6M13 7h6"/></>,
    warning: <><path d="m12 3 9 17H3L12 3Z"/><path d="M12 9v4M12 17h.01"/></>,
    orders: <><path d="M7 3h10v4H7zM5 5v16h14V5M8 11h8M8 15h8"/></>,
    customers: <><circle cx="9" cy="8" r="3"/><circle cx="17" cy="9" r="2"/><path d="M3 20c0-4 2-6 6-6s6 2 6 6M15 15c3 0 5 1.5 5 4"/></>,
    payment: <><rect x="3" y="6" width="18" height="12" rx="2"/><path d="M3 10h18M7 15h3"/></>,
    completed: <><circle cx="12" cy="12" r="9"/><path d="m8 12 2.5 2.5L16.5 9"/></>,
    reports: <><path d="M5 20V10M12 20V4M19 20v-7"/></>,
    inventory: <><path d="m4 7 8-4 8 4-8 4-8-4Z"/><path d="m4 7v10l8 4 8-4V7M12 11v10"/></>,
    settings: <><circle cx="12" cy="12" r="3"/><path d="M19 12a7 7 0 0 0-.1-1l2-1.5-2-3.4-2.4 1a7 7 0 0 0-1.7-1L14.5 3h-5l-.4 3.1a7 7 0 0 0-1.7 1l-2.4-1-2 3.4L5.1 11a7 7 0 0 0 0 2L3 14.5l2 3.4 2.4-1a7 7 0 0 0 1.7 1l.4 3.1h5l.4-3.1a7 7 0 0 0 1.7-1l2.4 1 2-3.4-2.1-1.5a7 7 0 0 0 .1-1Z"/></>,
    arrow: <><path d="M5 12h14M14 7l5 5-5 5"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className={`${className} fill-none stroke-current stroke-[1.8]`} strokeLinecap="round" strokeLinejoin="round">{paths[name]}</svg>
}

function KpiCard({ label, value, caption, icon, tone }: { label: string; value: string; caption: string; icon: IconName; tone: 'blue' | 'green' | 'slate' | 'violet' | 'amber' }) {
  const tones = { blue: 'bg-blue-50 text-blue-700', green: 'bg-emerald-50 text-emerald-700', slate: 'bg-slate-100 text-slate-600', violet: 'bg-violet-50 text-violet-700', amber: 'bg-amber-50 text-amber-700' }
  return <div className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm"><div className="flex items-start justify-between gap-3"><div><p className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</p><p className="mt-2 text-3xl font-extrabold tabular-nums tracking-tight text-[#0f2856]">{value}</p></div><span className={`grid size-10 shrink-0 place-items-center rounded-lg ${tones[tone]}`}><Icon name={icon}/></span></div><p className="mt-3 text-xs leading-5 text-slate-500">{caption}</p></div>
}

function BarList({ rows, format }: { rows: Array<{ id: string; label: string; value: number }>; format: (value: number) => string }) {
  const maximum = Math.max(0, ...rows.map((row) => row.value))
  if (!rows.length) return <p className="rounded-lg bg-slate-50 px-4 py-6 text-center text-sm text-slate-500">No data is available for this scope.</p>
  return <div className="space-y-4">{rows.map((row) => <div key={row.id}><div className="mb-1.5 flex items-center justify-between gap-3 text-sm"><span className="truncate font-medium text-slate-700" title={row.label}>{row.label}</span><span className="shrink-0 font-bold tabular-nums text-[#17365d]">{format(row.value)}</span></div><div className="h-2 overflow-hidden rounded-full bg-slate-100" role="img" aria-label={`${row.label}: ${format(row.value)}`}><div className="h-full rounded-full bg-[#2f8190]" style={{ width: `${maximum === 0 ? 0 : (row.value / maximum) * 100}%` }}/></div></div>)}</div>
}

function Panel({ title, description, children }: { title: string; description?: string; children: React.ReactNode }) {
  return <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm"><div className="mb-5"><h2 className="text-lg font-extrabold text-[#0f2856]">{title}</h2>{description ? <p className="mt-1 text-sm text-slate-500">{description}</p> : null}</div>{children}</section>
}

export default async function SuperAdminPage({ searchParams }: { searchParams: SearchParams }) {
  const query = await searchParams
  let branch: string | null
  let period: ReturnType<typeof normalizeReportPeriod>
  try {
    if (Object.keys(query).some((key) => key !== 'branch' && key !== 'period')) throw new Error('Only branch and period filters are supported on the dashboard.')
    if (query.period === 'custom') throw new Error('Custom date ranges are available under Detailed Reporting.')
    branch = normalizeBranch(query.branch)
    period = normalizeReportPeriod(query)
    if (period.mode === 'custom') throw new Error('Custom date ranges are available under Detailed Reporting.')
  } catch (error) {
    return <main className="mx-auto max-w-3xl px-4 py-8 sm:px-8"><h1 className="text-2xl font-bold text-[#17365d]">Dashboard</h1><p role="alert" className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-red-800">{error instanceof Error ? error.message : 'Invalid dashboard filters.'}</p><Link href="/super-admin" className="mt-4 inline-flex min-h-11 items-center rounded-lg bg-[#17365d] px-4 text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Return to dashboard</Link></main>
  }

  const [report, branchManagement] = await Promise.all([getSuperAdminReport(branch, period), getBranchManagement()])
  const selectedBranch = report.report.selected_branch_id
  const reportParams = new URLSearchParams({ period: period.mode })
  if (selectedBranch) reportParams.set('branch', selectedBranch)
  const inventoryExceptions = report.inventory_status.filter((row) => row.stock_status !== 'in_stock')
  const recentInventoryExceptions = inventoryExceptions.slice(0, 5)
  const scopedManagedBranches = selectedBranch ? branchManagement.branches.filter((item) => item.id === selectedBranch) : branchManagement.branches
  const branchAdminCount = scopedManagedBranches.filter((item) => item.branch_admin !== null).length
  const kpis = report.kpis
  const operations = report.order_operations
  const revenue = report.revenue_payments
  const maximumServiceOrders = Math.max(0, ...report.service_performance.map((row) => row.orders_received))
  const management = [
    { href: `/super-admin/reports?${reportParams.toString()}`, title: 'Detailed Reporting', description: 'Explore performance, operations, and exports.', icon: 'reports' as const },
    { href: '/super-admin/inventory', title: 'Inventory Administration', description: 'Review stock levels and inventory activity.', icon: 'inventory' as const },
    { href: '/super-admin/branches', title: 'Branch Management', description: 'Manage branch locations and status.', icon: 'branch' as const },
    { href: '/super-admin/staff', title: 'Staff Management', description: 'Manage Branch Admin assignments and access.', icon: 'staff' as const },
    { href: '/super-admin/configuration', title: 'Global Configuration', description: 'Maintain system-wide service settings.', icon: 'settings' as const },
  ]

  return <main className="mx-auto max-w-[90rem] space-y-6 px-4 py-7 sm:px-6 lg:px-8">
    <header className="flex flex-col gap-5 xl:flex-row xl:items-end xl:justify-between"><div><h1 className="text-3xl font-extrabold tracking-tight text-[#0f2856]">Dashboard</h1><p className="mt-1 text-slate-600">Overview of SwiftPress branches and administration.</p><p className="mt-3 text-sm text-slate-500"><span className="font-semibold text-slate-700">{report.report.selected_branch_name ?? 'All branches'}</span><span aria-hidden="true"> · </span>{formatDate(report.report.start_date)} – {formatDate(report.report.end_date)}</p></div>
      <div className="grid gap-3 sm:grid-cols-2 xl:w-[34rem]"><form method="get" action="/super-admin" className="flex items-end gap-2"><div className="min-w-0 flex-1"><label htmlFor="dashboard-branch" className="mb-1.5 block text-xs font-bold uppercase tracking-wide text-slate-500">Branch scope</label><select id="dashboard-branch" name="branch" defaultValue={selectedBranch ?? ''} className="min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-sm text-slate-700 shadow-sm outline-none focus-visible:ring-2 focus-visible:ring-blue-700"><option value="">All branches</option>{report.branches.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}</select><input type="hidden" name="period" value={period.mode}/></div><button type="submit" className="min-h-11 rounded-lg bg-[#17365d] px-4 text-sm font-bold text-white outline-none hover:bg-[#102b4a] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">Apply</button></form>
        <form method="get" action="/super-admin" className="flex items-end gap-2"><div className="min-w-0 flex-1"><label htmlFor="dashboard-period" className="mb-1.5 block text-xs font-bold uppercase tracking-wide text-slate-500">Reporting period</label><select id="dashboard-period" name="period" defaultValue={period.mode} className="min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-sm text-slate-700 shadow-sm outline-none focus-visible:ring-2 focus-visible:ring-blue-700"><option value="day">Current Day</option><option value="week">Current Week</option><option value="month">Current Month</option></select>{selectedBranch ? <input type="hidden" name="branch" value={selectedBranch}/> : null}</div><button type="submit" className="min-h-11 rounded-lg bg-[#17365d] px-4 text-sm font-bold text-white outline-none hover:bg-[#102b4a] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">Apply</button></form></div>
    </header>

    <section aria-label="Enterprise summary" className="grid gap-3 sm:grid-cols-2 xl:grid-cols-5"><KpiCard label="Total Branches" value={number.format(kpis.branch_count)} caption="Branches in the selected scope" icon="branch" tone="blue"/><KpiCard label="Active Branches" value={number.format(kpis.active_branch_count)} caption="Currently active locations" icon="check" tone="green"/><KpiCard label="Inactive Branches" value={number.format(kpis.branch_count - kpis.active_branch_count)} caption="Locations currently inactive" icon="pause" tone="slate"/><KpiCard label="Branch Admins" value={number.format(branchAdminCount)} caption="Assigned in the selected scope" icon="staff" tone="violet"/><KpiCard label="Inventory Exceptions" value={number.format(inventoryExceptions.length)} caption={`${number.format(kpis.low_stock_items)} low · ${number.format(kpis.out_of_stock_items)} out`} icon="warning" tone="amber"/></section>

    <section aria-labelledby="analytics-heading"><div className="mb-3"><h2 id="analytics-heading" className="text-xl font-extrabold text-[#0f2856]">Performance &amp; Analytics</h2><p className="mt-1 text-sm text-slate-500">Branch and service performance for the selected period.</p></div><div className="grid gap-4 lg:grid-cols-3"><Panel title="Revenue by Branch" description="Collected successful payments"><BarList rows={report.branch_performance.map((row) => ({ id: row.branch_id, label: row.branch_name, value: row.collected_revenue }))} format={(value) => currency.format(value)}/><div className="mt-4 flex justify-between border-t border-slate-100 pt-3 text-xs text-slate-400"><span>₱0 baseline</span><span>Highest {currency.format(Math.max(0, ...report.branch_performance.map((row) => row.collected_revenue)))}</span></div></Panel><Panel title="Orders by Branch" description="Orders received"><BarList rows={report.branch_performance.map((row) => ({ id: row.branch_id, label: row.branch_name, value: row.orders_received }))} format={(value) => number.format(value)}/><div className="mt-4 flex justify-between border-t border-slate-100 pt-3 text-xs text-slate-400"><span>0 baseline</span><span>Highest {number.format(Math.max(0, ...report.branch_performance.map((row) => row.orders_received)))}</span></div></Panel><Panel title="Top Services" description="Ranked by existing order share calculation"><div className="space-y-4">{report.service_performance.map((row) => <div key={row.service_code}><div className="mb-1.5 flex justify-between gap-3 text-sm"><span className="truncate font-medium text-slate-700">{row.service_display_name}</span><span className="shrink-0 font-bold tabular-nums text-[#17365d]">{number.format(row.orders_received)} <span className="font-normal text-slate-400">({number.format(row.percentage_of_orders)}%)</span></span></div><div className="h-2 overflow-hidden rounded-full bg-slate-100" role="img" aria-label={`${row.service_display_name}: ${number.format(row.orders_received)} orders, ${number.format(row.percentage_of_orders)} percent`}><div className="h-full rounded-full bg-[#315fdc]" style={{ width: `${maximumServiceOrders === 0 ? 0 : (row.orders_received / maximumServiceOrders) * 100}%` }}/></div></div>)}</div></Panel></div></section>

    <div className="grid gap-4 xl:grid-cols-[minmax(0,1fr)_minmax(32rem,1.15fr)]"><Panel title="Operational Snapshot" description="Selected-period activity and current order status"><div className="grid grid-cols-2 gap-3 sm:grid-cols-4">{[
      { label: 'Confirmed Orders', value: kpis.confirmed_orders, icon: 'orders' as const, tone: 'bg-blue-50 text-blue-700' }, { label: 'Customers Served', value: kpis.total_customers_served, icon: 'customers' as const, tone: 'bg-violet-50 text-violet-700' }, { label: 'Successful Payments', value: revenue.successful_payment_count, icon: 'payment' as const, tone: 'bg-emerald-50 text-emerald-700' }, { label: 'Completed Orders', value: kpis.completed_orders, icon: 'completed' as const, tone: 'bg-teal-50 text-teal-700' },
    ].map((item) => <div key={item.label} className="rounded-lg border border-slate-100 bg-slate-50/70 p-3"><span className={`grid size-9 place-items-center rounded-lg ${item.tone}`}><Icon name={item.icon} className="size-4"/></span><p className="mt-3 text-2xl font-extrabold tabular-nums text-[#0f2856]">{number.format(item.value)}</p><p className="mt-1 text-xs font-medium text-slate-500">{item.label}</p></div>)}</div>
      <div className="mt-5 border-t border-slate-100 pt-4"><p className="text-xs font-bold uppercase tracking-wide text-slate-400">Current order status</p><div className="mt-3 flex flex-wrap gap-2">{[
        ['Pending', operations.current_status_counts.pending, 'bg-slate-100 text-slate-700'], ['Confirmed', operations.current_status_counts.confirmed, 'bg-blue-50 text-blue-700'], ['Processing', operations.current_status_counts.processing, 'bg-sky-50 text-sky-700'], ['Ready', operations.current_status_counts.ready_for_claiming, 'bg-amber-50 text-amber-800'], ['Completed', operations.current_status_counts.completed, 'bg-emerald-50 text-emerald-700'],
      ].map(([label, value, style]) => <span key={String(label)} className={`rounded-full px-3 py-1.5 text-xs font-semibold ${style}`}>{label} <strong className="ml-1 tabular-nums">{value}</strong></span>)}</div></div>
      <dl className="mt-5 grid grid-cols-2 gap-4 border-t border-slate-100 pt-4 text-sm sm:grid-cols-4"><div><dt className="text-xs text-slate-500">Collected Revenue</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{currency.format(revenue.collected_revenue)}</dd></div><div><dt className="text-xs text-slate-500">Active Orders</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{number.format(kpis.active_orders)}</dd></div><div><dt className="text-xs text-slate-500">Standard Queue</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{number.format(kpis.current_standard_queue_count)}</dd></div><div><dt className="text-xs text-slate-500">Walk-In Orders</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{number.format(kpis.walk_in_orders)}</dd></div></dl></Panel>

      <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm"><div className="flex items-start justify-between gap-4 border-b border-slate-100 p-5"><div><h2 className="text-lg font-extrabold text-[#0f2856]">Recent Inventory Exceptions</h2><p className="mt-1 text-sm text-slate-500">Current low-stock and out-of-stock items.</p></div><Link href="/super-admin/inventory" className="inline-flex min-h-9 shrink-0 items-center gap-1.5 rounded-lg px-2 text-sm font-bold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700"><span>View All</span><Icon name="arrow" className="size-4"/></Link></div>{recentInventoryExceptions.length === 0 ? <p className="m-5 rounded-lg bg-emerald-50 px-4 py-6 text-center text-sm font-medium text-emerald-700">No inventory exceptions for this scope.</p> : <div className="overflow-x-auto"><table className="min-w-full text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500"><tr>{['Item', 'Branch', 'On Hand', 'Minimum', 'Status'].map((label) => <th key={label} scope="col" className="whitespace-nowrap px-4 py-3 font-semibold">{label}</th>)}</tr></thead><tbody className="divide-y divide-slate-100">{recentInventoryExceptions.map((row) => <tr key={`${row.branch_id}:${row.item_code}`}><td className="whitespace-nowrap px-4 py-3 font-semibold text-slate-700">{row.item_display_name}</td><td className="whitespace-nowrap px-4 py-3 text-slate-600">{row.branch_name}</td><td className="whitespace-nowrap px-4 py-3 tabular-nums text-slate-600">{quantity.format(row.quantity_on_hand)} {row.base_unit}</td><td className="whitespace-nowrap px-4 py-3 tabular-nums text-slate-600">{quantity.format(row.minimum_threshold)} {row.base_unit}</td><td className="whitespace-nowrap px-4 py-3"><span className={`rounded-full px-2.5 py-1 text-xs font-bold ${row.stock_status === 'low_stock' ? 'bg-amber-100 text-amber-900' : 'bg-red-50 text-red-700'}`}>{row.stock_status === 'low_stock' ? 'Low Stock' : 'Out of Stock'}</span></td></tr>)}</tbody></table></div>}{inventoryExceptions.length > recentInventoryExceptions.length ? <p className="border-t border-slate-100 px-5 py-3 text-xs text-slate-500">Showing {recentInventoryExceptions.length} of {inventoryExceptions.length} exceptions.</p> : null}</section></div>

    <section aria-labelledby="workspace-heading" className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm"><div className="mb-5"><h2 id="workspace-heading" className="text-lg font-extrabold text-[#0f2856]">Management Workspace</h2><p className="mt-1 text-sm text-slate-500">Manage SwiftPress operations using the existing administration modules.</p></div><nav aria-label="Management workspace" className="grid gap-3 sm:grid-cols-2 xl:grid-cols-5">{management.map((item) => <Link key={item.href} href={item.href} className="group flex min-h-32 flex-col rounded-lg border border-slate-200 bg-slate-50/70 p-3 outline-none transition hover:-translate-y-0.5 hover:border-teal-200 hover:bg-white hover:shadow-sm focus-visible:ring-2 focus-visible:ring-teal-700 motion-reduce:transform-none"><span className="grid size-9 place-items-center rounded-lg bg-[#e6f4f2] text-[#176b70]"><Icon name={item.icon} className="size-4"/></span><span className="mt-3 font-extrabold text-[#0f2856]">{item.title}</span><span className="mt-1 text-xs leading-5 text-slate-500">{item.description}</span><span className="mt-auto pt-2 text-teal-700 transition-transform group-hover:translate-x-1 motion-reduce:transform-none"><Icon name="arrow" className="size-4"/></span></Link>)}</nav></section>
  </main>
}
