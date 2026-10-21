import { OrderFinancialLookup } from '../../components/super-admin/order-financial-lookup'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import Link from 'next/link'

import { SUPER_ADMIN_STAT_CARD_SURFACE, SUPER_ADMIN_STAT_ICON } from '../../components/super-admin/stat-card-styles'
import { StatusBadge } from '../../components/super-admin/status-badge'
import { getBranchManagement } from '../../lib/super-admin/branch-management'
import { getSuperAdminReport, normalizeBranch, normalizeReportPeriod } from '../../lib/super-admin/reporting-and-export'

type SearchParams = Promise<Record<string, string | string[] | undefined>>
type IconName = 'branch' | 'check' | 'pause' | 'staff' | 'warning' | 'orders' | 'customers' | 'payment' | 'completed' | 'reports' | 'inventory' | 'settings' | 'arrow'

const number = new Intl.NumberFormat('en-PH')
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const currency = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP', maximumFractionDigits: 0 })
const appliedDate = new Intl.DateTimeFormat('en-US', { timeZone: 'Asia/Manila', month: 'short', day: 'numeric', year: 'numeric' })

function formatAppliedDateRange(startDate: string, endDate: string) {
  const start = new Date(`${startDate}T12:00:00+08:00`)
  const end = new Date(`${endDate}T12:00:00+08:00`)
  if (startDate === endDate) return appliedDate.format(start)

  const startMonth = start.toLocaleString('en-US', { timeZone: 'Asia/Manila', month: 'short' })
  const endMonth = end.toLocaleString('en-US', { timeZone: 'Asia/Manila', month: 'short' })
  const startDay = start.toLocaleString('en-US', { timeZone: 'Asia/Manila', day: 'numeric' })
  const endDay = end.toLocaleString('en-US', { timeZone: 'Asia/Manila', day: 'numeric' })
  const startYear = start.toLocaleString('en-US', { timeZone: 'Asia/Manila', year: 'numeric' })
  const endYear = end.toLocaleString('en-US', { timeZone: 'Asia/Manila', year: 'numeric' })

  if (startYear !== endYear) return `${startMonth} ${startDay}, ${startYear} – ${endMonth} ${endDay}, ${endYear}`
  if (startMonth === endMonth) return `${startMonth} ${startDay} – ${endDay}, ${endYear}`
  return `${startMonth} ${startDay} – ${endMonth} ${endDay}, ${endYear}`
}
function displayUnit(value: string) {
  if (value === 'square_foot') return 'sq ft'
  return value.replaceAll('_', ' ')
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

function SelectChevron() {
  return <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-3 flex items-center text-slate-500"><svg viewBox="0 0 20 20" fill="currentColor" className="size-4"><path fillRule="evenodd" d="M5.22 7.22a.75.75 0 0 1 1.06 0L10 10.94l3.72-3.72a.75.75 0 1 1 1.06 1.06l-4.25 4.25a.75.75 0 0 1-1.06 0L5.22 8.28a.75.75 0 0 1 0-1.06Z" clipRule="evenodd" /></svg></span>
}

function KpiCard({ label, value, caption, icon, tone }: { label: string; value: string; caption: string; icon: IconName; tone: 'blue' | 'green' | 'slate' | 'violet' | 'amber' }) {
  const tones = {
    blue: { rail: 'bg-blue-600', icon: 'bg-blue-50 text-blue-700 ring-blue-100 group-hover:bg-blue-100 group-hover:ring-blue-200' },
    green: { rail: 'bg-emerald-600', icon: 'bg-emerald-50 text-emerald-700 ring-emerald-100 group-hover:bg-emerald-100 group-hover:ring-emerald-200' },
    slate: { rail: 'bg-slate-400', icon: 'bg-slate-100 text-slate-600 ring-slate-200 group-hover:bg-slate-200 group-hover:ring-slate-300' },
    violet: { rail: 'bg-violet-600', icon: 'bg-violet-50 text-violet-700 ring-violet-100 group-hover:bg-violet-100 group-hover:ring-violet-200' },
    amber: { rail: 'bg-amber-500', icon: 'bg-amber-50 text-amber-700 ring-amber-200 group-hover:bg-amber-100 group-hover:ring-amber-300' },
  }
  return <div className={`${SUPER_ADMIN_STAT_CARD_SURFACE} p-4`}><div className="flex items-start justify-between gap-3"><div className="flex min-w-0 items-center gap-2.5"><span aria-hidden="true" className={`h-6 w-1 shrink-0 rounded-full ${tones[tone].rail}`}/><p className="min-w-0 text-sm font-semibold text-slate-600">{label}</p></div><span className={`grid size-9 place-items-center rounded-lg ${SUPER_ADMIN_STAT_ICON} ${tones[tone].icon}`}><Icon name={icon} className="size-4"/></span></div><p className="mt-3 text-2xl font-extrabold tabular-nums tracking-tight text-[#0f2856]">{value}</p><p className="mt-auto pt-2 text-xs leading-5 text-slate-500">{caption}</p></div>
}

function BranchBarChart({ rows, format, color, zeroMessage }: { rows: Array<{ id: string; label: string; value: number }>; format: (value: number) => string; color: string; zeroMessage: string }) {
  const maximum = Math.max(0, ...rows.map((row) => row.value))
  if (!rows.length) return <p className="grid min-h-36 place-items-center rounded-lg bg-slate-50 px-4 text-center text-sm text-slate-500">No data is available for this scope.</p>
  if (maximum === 0) return <div className="relative grid min-h-36 place-items-center overflow-hidden rounded-lg bg-slate-50/70 px-6"><span aria-hidden="true" className="absolute inset-x-5 bottom-8 border-b border-slate-300"/><span aria-hidden="true" className="absolute bottom-8 left-5 top-5 border-l border-slate-200"/><p className="relative text-center text-sm font-medium text-slate-500">{zeroMessage}</p><p className="absolute inset-x-6 bottom-2 truncate text-center text-[0.65rem] text-slate-400">{rows.map((row) => row.label).join('  ·  ')}</p></div>
  return <div className="space-y-4">{rows.map((row) => <div key={row.id} className="grid grid-cols-[minmax(6.5rem,.7fr)_minmax(7rem,1.6fr)_auto] items-center gap-3"><span className="min-w-0 truncate text-sm font-medium leading-5 text-slate-700" title={row.label}>{row.label}</span><div className="relative h-7 overflow-hidden rounded-md bg-slate-100" role="img" aria-label={`${row.label}: ${format(row.value)}`}><span aria-hidden="true" className={`absolute inset-y-0 left-0 rounded-md ${color}`} style={{ width: `${(row.value / maximum) * 100}%` }}/></div><span className="min-w-16 text-right text-sm font-bold tabular-nums text-[#17365d]">{format(row.value)}</span></div>)}</div>
}

function Panel({ title, description, children, className = '' }: { title: string; description?: string; children: React.ReactNode; className?: string }) {
  return <section className={`rounded-xl border border-sky-100 bg-sky-50/55 p-5 shadow-[0_8px_22px_-18px_rgba(15,40,86,0.45)] ${className}`}><div className="mb-4"><h2 className="text-lg font-extrabold text-[#0f2856]">{title}</h2>{description ? <p className="mt-1 text-sm text-slate-500">{description}</p> : null}</div>{children}</section>
}

export default async function SuperAdminPage({ searchParams }: { searchParams: SearchParams }) {
  const { shop_name: shopName } = await getPublicShopBranding()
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
    return <main className="mx-auto max-w-3xl px-4 py-8 sm:px-8"><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Dashboard</h1><p role="alert" className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-red-800">{error instanceof Error ? error.message : 'Invalid dashboard filters.'}</p><Link href="/super-admin" className="mt-4 inline-flex min-h-11 items-center rounded-lg bg-[#17365d] px-4 text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Return to dashboard</Link></main>
  }

  const [report, branchManagement] = await Promise.all([getSuperAdminReport(branch, period), getBranchManagement()])
  const selectedBranch = report.report.selected_branch_id
  const appliedBranchLabel = report.report.selected_branch_name ?? 'All Branches'
  const appliedPeriodLabel = period.mode === 'day' ? 'Today' : period.mode === 'week' ? 'This Week' : 'This Month'
  const appliedDateLabel = formatAppliedDateRange(period.startDate, period.endDate)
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
    { href: `/super-admin/reports?${reportParams.toString()}`, title: 'Reporting', icon: 'reports' as const, surface: 'border-blue-100 bg-blue-50/45 hover:border-blue-200 hover:bg-blue-50/70' },
    { href: '/super-admin/inventory', title: 'Inventory', icon: 'inventory' as const, surface: 'border-teal-100 bg-teal-50/45 hover:border-teal-200 hover:bg-teal-50/70' },
    { href: '/super-admin/branches', title: 'Branches', icon: 'branch' as const, surface: 'border-sky-100 bg-sky-50/45 hover:border-sky-200 hover:bg-sky-50/70' },
    { href: '/super-admin/staff', title: 'Staff', icon: 'staff' as const, surface: 'border-violet-100 bg-violet-50/40 hover:border-violet-200 hover:bg-violet-50/65' },
    { href: '/super-admin/configuration', title: 'Configuration', icon: 'settings' as const, surface: 'border-slate-200 bg-slate-50/70 hover:border-slate-300 hover:bg-slate-100/70' },
  ]

  return <main className="mx-auto max-w-[90rem] space-y-6 px-4 py-7 sm:px-6 lg:px-8">
    <header className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between"><div className="min-w-0"><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Dashboard</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600 sm:text-base">Overview of {shopName} branches and administration.</p></div>
      <div className="flex max-w-full flex-wrap items-center gap-2 sm:justify-end"><span className="max-w-56 truncate rounded-full bg-slate-100 px-3 py-2 text-xs font-semibold text-slate-700" title={appliedBranchLabel}>{appliedBranchLabel}</span><span className="rounded-full bg-slate-100 px-3 py-2 text-xs font-semibold text-slate-700">{appliedPeriodLabel}</span><span className="whitespace-nowrap px-1 text-xs font-medium text-slate-500">{appliedDateLabel}</span><details className="group relative shrink-0"><summary className="flex min-h-10 cursor-pointer list-none items-center gap-2 rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-[#17365d] shadow-sm outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 [&::-webkit-details-marker]:hidden"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-4 fill-none stroke-current stroke-2" strokeLinecap="round"><path d="M4 5h16M7 12h10M10 19h4"/></svg>Filters</summary><section aria-label="Dashboard filters" className="absolute right-0 top-[calc(100%+0.5rem)] z-30 w-[min(28rem,calc(100vw-2rem))] rounded-xl border border-slate-200 bg-white p-4 shadow-xl"><div className="mb-3"><h2 className="font-bold text-[#17365d]">Dashboard Filters</h2><p className="mt-0.5 text-xs text-slate-500">Choose a branch scope and reporting period, then apply.</p></div><form method="get" action="/super-admin"><div className="grid gap-3 sm:grid-cols-2"><label htmlFor="dashboard-branch" className="text-sm font-semibold text-slate-700">Branch Scope<span className="relative mt-1 block"><select id="dashboard-branch" name="branch" defaultValue={selectedBranch ?? ''} className="min-h-11 w-full appearance-none rounded-lg border border-slate-300 bg-white px-3 pr-10 text-sm font-normal text-slate-700 outline-none focus-visible:ring-2 focus-visible:ring-teal-700"><option value="">All branches</option>{report.branches.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}</select><SelectChevron /></span></label><label htmlFor="dashboard-period" className="text-sm font-semibold text-slate-700">Reporting Period<span className="relative mt-1 block"><select id="dashboard-period" name="period" defaultValue={period.mode} className="min-h-11 w-full appearance-none rounded-lg border border-slate-300 bg-white px-3 pr-10 text-sm font-normal text-slate-700 outline-none focus-visible:ring-2 focus-visible:ring-teal-700"><option value="day">Today</option><option value="week">This Week</option><option value="month">This Month</option></select><SelectChevron /></span></label></div><div className="mt-4 flex justify-end border-t border-slate-200 pt-3"><button type="submit" className="inline-flex min-h-11 items-center justify-center rounded-lg bg-teal-700 px-4 text-sm font-semibold text-white outline-none hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">Apply Filters</button></div></form></section></details></div>
    </header>

    <section aria-label="Enterprise summary" className="grid gap-3 sm:grid-cols-2 xl:grid-cols-5"><KpiCard label="Total Branches" value={number.format(kpis.branch_count)} caption="Branches in the selected scope" icon="branch" tone="blue"/><KpiCard label="Active Branches" value={number.format(kpis.active_branch_count)} caption="Currently active locations" icon="check" tone="green"/><KpiCard label="Inactive Branches" value={number.format(kpis.branch_count - kpis.active_branch_count)} caption="Locations currently inactive" icon="pause" tone="slate"/><KpiCard label="Branch Admins" value={number.format(branchAdminCount)} caption="Assigned in the selected scope" icon="staff" tone="violet"/><KpiCard label="Inventory Exceptions" value={number.format(inventoryExceptions.length)} caption={`${number.format(kpis.low_stock_items)} low · ${number.format(kpis.out_of_stock_items)} out`} icon="warning" tone="amber"/></section>

    <section aria-labelledby="analytics-heading" className="@container rounded-xl border border-slate-200 bg-white p-5 shadow-[0_10px_26px_-20px_rgba(15,40,86,0.45)] sm:p-6">
      <div><h2 id="analytics-heading" className="text-xl font-extrabold text-[#0f2856] sm:text-2xl">Performance Overview</h2><p className="mt-1 text-sm text-slate-500">Branch and service performance for the selected period.</p></div>
      <div className="mt-5 grid gap-6 @min-[64rem]:grid-cols-5">
        <section className="@min-[64rem]:col-span-3" aria-labelledby="revenue-chart-heading"><div className="mb-3"><h3 id="revenue-chart-heading" className="text-base font-bold text-[#0f2856]">Revenue by Branch</h3><p className="mt-0.5 text-xs text-slate-500">Collected successful payments</p></div><BranchBarChart rows={report.branch_performance.map((row) => ({ id: row.branch_id, label: row.branch_name, value: row.collected_revenue }))} format={(value) => currency.format(value)} color="bg-[#2f8190]" zeroMessage="No revenue recorded for this period."/></section>
        <section className="@min-[64rem]:col-span-2" aria-labelledby="orders-chart-heading"><div className="mb-3"><h3 id="orders-chart-heading" className="text-base font-bold text-[#0f2856]">Orders by Branch</h3><p className="mt-0.5 text-xs text-slate-500">Orders received</p></div><BranchBarChart rows={report.branch_performance.map((row) => ({ id: row.branch_id, label: row.branch_name, value: row.orders_received }))} format={(value) => number.format(value)} color="bg-[#315fdc]" zeroMessage="No orders recorded for this period."/></section>
        <section className="rounded-xl border border-sky-100 bg-sky-50/45 p-4 @min-[64rem]:col-span-5" aria-labelledby="services-chart-heading">
          <div className="mb-3"><h3 id="services-chart-heading" className="text-base font-bold text-[#0f2856]">Top Services</h3><p className="mt-0.5 text-xs text-slate-500">Ranked by existing order share calculation</p></div>
          {maximumServiceOrders === 0 ? <p className="rounded-lg bg-slate-50 px-4 py-3 text-center text-sm font-medium text-slate-500">No service activity recorded for this period.</p> : <div className="space-y-4">{report.service_performance.map((row) => <div key={row.service_code}><div className="mb-1.5 flex justify-between gap-3 text-sm"><span className="truncate font-medium text-slate-700">{row.service_display_name}</span><span className="shrink-0 font-bold tabular-nums text-[#17365d]">{number.format(row.orders_received)} <span className="font-normal text-slate-400">({number.format(row.percentage_of_orders)}%)</span></span></div><div className="h-2.5 overflow-hidden rounded-full bg-slate-100" role="img" aria-label={`${row.service_display_name}: ${number.format(row.orders_received)} orders, ${number.format(row.percentage_of_orders)} percent`}><div className="h-full rounded-full bg-[#315fdc]" style={{ width: `${(row.orders_received / maximumServiceOrders) * 100}%` }}/></div></div>)}</div>}
        </section>
      </div>
    </section>

    <section aria-label="Operations" className="@container grid items-start gap-4 @min-[72rem]:grid-cols-[minmax(0,.9fr)_minmax(34rem,1.1fr)]"><Panel title="Operational Snapshot" description="Selected-period activity and current order status"><dl className="grid grid-cols-2 gap-y-4 divide-x divide-slate-200 sm:grid-cols-4">{[
      { label: 'Confirmed Orders', value: kpis.confirmed_orders }, { label: 'Customers Served', value: kpis.total_customers_served }, { label: 'Successful Payments', value: revenue.successful_payment_count }, { label: 'Completed Orders', value: kpis.completed_orders },
    ].map((item) => <div key={item.label} className="px-3 first:pl-0 last:pr-0"><dt className="text-xs font-semibold leading-5 text-slate-500">{item.label}</dt><dd className="mt-1 text-2xl font-extrabold tabular-nums text-[#0f2856]">{number.format(item.value)}</dd></div>)}</dl>
      <div className="mt-5 border-t border-slate-100 pt-4"><p className="text-xs font-bold uppercase tracking-wide text-slate-400">Current order status</p><div className="mt-3 flex flex-wrap gap-2">{([
        ['Pending', operations.current_status_counts.pending, 'slate'], ['Confirmed', operations.current_status_counts.confirmed, 'blue'], ['Processing', operations.current_status_counts.processing, 'blue'], ['Ready', operations.current_status_counts.ready_for_claiming, 'amber'], ['Completed', operations.current_status_counts.completed, 'emerald'],
      ] as const).map(([label, value, tone]) => <StatusBadge key={label} tone={tone}>{label} <strong className="ml-1 tabular-nums">{value}</strong></StatusBadge>)}</div></div>
      <dl className="mt-5 grid grid-cols-2 gap-4 border-t border-slate-100 pt-4 text-sm sm:grid-cols-4"><div><dt className="text-xs text-slate-500">Collected Revenue</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{currency.format(revenue.collected_revenue)}</dd></div><div><dt className="text-xs text-slate-500">Active Orders</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{number.format(kpis.active_orders)}</dd></div><div><dt className="text-xs text-slate-500">Standard Queue</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{number.format(kpis.current_standard_queue_count)}</dd></div><div><dt className="text-xs text-slate-500">Walk-In Orders</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{number.format(kpis.walk_in_orders)}</dd></div></dl></Panel>

      <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm"><div className="flex items-start justify-between gap-4 border-b border-slate-100 p-4 sm:px-5"><div><h2 className="text-lg font-extrabold text-[#0f2856]">Recent Inventory Exceptions</h2><p className="mt-1 text-sm text-slate-500">Current low-stock and out-of-stock items.</p></div><Link href="/super-admin/inventory" className="inline-flex min-h-9 shrink-0 items-center gap-1.5 rounded-lg px-2 text-sm font-bold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700"><span>View All</span><Icon name="arrow" className="size-4"/></Link></div>{recentInventoryExceptions.length === 0 ? <p className="m-5 rounded-lg bg-emerald-50 px-4 py-6 text-center text-sm font-medium text-emerald-700">No inventory exceptions for this scope.</p> : <div className="overflow-x-auto"><table className="w-full min-w-[36rem] table-fixed text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500"><tr><th scope="col" className="w-[24%] px-3 py-3 font-semibold sm:px-4">Item</th><th scope="col" className="w-[20%] px-3 py-3 font-semibold sm:px-4">Branch</th><th scope="col" className="w-[18%] px-3 py-3 font-semibold sm:px-4">On Hand</th><th scope="col" className="w-[18%] px-3 py-3 font-semibold sm:px-4">Minimum</th><th scope="col" className="w-[20%] px-3 py-3 font-semibold sm:px-4">Status</th></tr></thead><tbody className="divide-y divide-slate-100">{recentInventoryExceptions.map((row) => <tr key={`${row.branch_id}:${row.item_code}`}><td className="break-words px-3 py-3 font-semibold leading-5 text-slate-700 sm:px-4">{row.item_display_name}</td><td className="break-words px-3 py-3 leading-5 text-slate-600 sm:px-4">{row.branch_name}</td><td className="whitespace-nowrap px-3 py-3 tabular-nums text-slate-600 sm:px-4">{quantity.format(row.quantity_on_hand)} {displayUnit(row.base_unit)}</td><td className="whitespace-nowrap px-3 py-3 tabular-nums text-slate-600 sm:px-4">{quantity.format(row.minimum_threshold)} {displayUnit(row.base_unit)}</td><td className="px-3 py-3 sm:px-4"><StatusBadge tone={row.stock_status === 'low_stock' ? 'amber' : 'red'}>{row.stock_status === 'low_stock' ? 'Low Stock' : 'Out of Stock'}</StatusBadge></td></tr>)}</tbody></table></div>}{inventoryExceptions.length > recentInventoryExceptions.length ? <p className="border-t border-slate-100 px-5 py-3 text-xs text-slate-500">Showing {recentInventoryExceptions.length} of {inventoryExceptions.length} exceptions.</p> : null}</section></section>

    <section aria-labelledby="workspace-heading" className="-mt-2"><h2 id="workspace-heading" className="mb-3 text-lg font-bold text-[#0f2856]">Quick Access</h2><nav aria-label="Quick access" className="grid gap-2 sm:grid-cols-2 xl:grid-cols-5">{management.map((item) => <Link key={item.href} href={item.href} className={`group flex min-h-14 items-center gap-3 rounded-lg border px-3 py-2.5 shadow-[0_6px_18px_-16px_rgba(15,40,86,0.45)] outline-none transition-[transform,box-shadow,border-color,background-color] duration-200 ease-out hover:-translate-y-0.5 hover:shadow-[0_10px_22px_-16px_rgba(15,40,86,0.5)] focus-visible:ring-2 focus-visible:ring-teal-700 motion-reduce:transform-none motion-reduce:transition-none ${item.surface}`}><span className="grid size-8 shrink-0 place-items-center rounded-lg bg-[#e6f4f2] text-[#176b70]"><Icon name={item.icon} className="size-4"/></span><span className="min-w-0 flex-1 text-sm font-bold text-[#0f2856]">{item.title}</span><span className="shrink-0 text-teal-700 transition-transform group-hover:translate-x-0.5 motion-reduce:transform-none motion-reduce:transition-none"><Icon name="arrow" className="size-4"/></span></Link>)}</nav></section>
    <OrderFinancialLookup/>
  </main>
}
