import { ProtectedScreen } from '@/components/layout/protected-screen'
import { RememberSummary } from '@/components/layout/screen-preview'
import Link from '@/web/link'

import { getDashboardInsights } from '../../lib/staff/dashboard-insights'
import { BranchOrderTable } from '../../components/staff/branch-order-table'
import { normalizeReportPeriod } from '../../lib/staff/branch-admin-reports'
import { getBranchAdminContext, getBranchDashboard } from '../../lib/staff/branch-admin-workspace'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

function MetricIcon({ kind }: { kind: 'active' | 'pending' | 'processing' | 'ready' }) {
  const paths = {
    active: <><rect x="4" y="3" width="16" height="18" rx="2"/><path d="M8 8h8M8 12h8M8 16h5"/></>,
    pending: <><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></>,
    processing: <><path d="M4 7h16M4 12h16M4 17h10"/><path d="m17 15 3 3-3 3"/></>,
    ready: <><path d="M4 13h16l-2 8H6l-2-8Z"/><path d="M8 13V8a4 4 0 0 1 8 0v5M9 17l2 2 4-4"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-6 fill-none stroke-current stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round">{paths[kind]}</svg>
}

function manilaDateKey() {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Manila', year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(new Date())
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]))
  return `${values.year}-${values.month}-${values.day}`
}

function shiftDate(value: string, days: number) {
  const [year, month, day] = value.split('-').map(Number)
  return new Date(Date.UTC(year, month - 1, day + days)).toISOString().slice(0, 10)
}

function OrdersTrend({ points }: { points: Array<{ date: string; ordersReceived: number }> }) {
  const width = 640
  const height = 240
  const left = 46
  const right = 30
  const top = 14
  const bottom = 36
  const chartWidth = width - left - right
  const chartHeight = height - top - bottom
  const actualMaximum = Math.max(0, ...points.map((point) => point.ordersReceived))
  const rawStep = actualMaximum === 0 ? 1 : actualMaximum / 3
  const magnitude = 10 ** Math.floor(Math.log10(rawStep))
  const normalizedStep = rawStep / magnitude
  const tickStep = actualMaximum <= 3 ? 1 : (normalizedStep <= 1 ? 1 : normalizedStep <= 2 ? 2 : normalizedStep <= 5 ? 5 : 10) * magnitude
  const maximum = actualMaximum === 0 ? 1 : Math.ceil(actualMaximum / tickStep) * tickStep
  const ticks = Array.from({ length: Math.round(maximum / tickStep) + 1 }, (_, index) => index * tickStep)
  const coordinates = points.map((point, index) => ({
    ...point,
    x: left + (points.length === 1 ? chartWidth / 2 : (index / (points.length - 1)) * chartWidth),
    y: top + chartHeight - (point.ordersReceived / maximum) * chartHeight,
  }))
  const polyline = coordinates.map((point) => `${point.x},${point.y}`).join(' ')
  const baseline = top + chartHeight
  const area = coordinates.length === 0 ? '' : `M ${coordinates[0].x} ${baseline} L ${polyline} L ${coordinates.at(-1)?.x ?? left} ${baseline} Z`

  return <svg role="img" aria-label={`Daily orders received for the past ${points.length} days`} viewBox={`0 0 ${width} ${height}`} className="h-auto w-full xl:h-full"><title>Daily orders received for the selected period</title>{coordinates.map((point) => <line key={point.date} x1={point.x} y1={top} x2={point.x} y2={baseline} stroke="#eef2f7" strokeWidth="1"/>)}{ticks.map((value) => { const y = top + chartHeight - (value / maximum) * chartHeight; return <g key={value}><line x1={left} y1={y} x2={width - right} y2={y} stroke={value === 0 ? '#cbd5e1' : '#e2e8f0'} strokeWidth="1"/><text x={left - 9} y={y + 4} textAnchor="end" className="fill-slate-400 text-[10px]">{value}</text></g> })}{area ? <path d={area} fill="#bfdbfe" fillOpacity="0.38"/> : null}<polyline points={polyline} fill="none" stroke="#315fdc" strokeWidth="2.75" strokeLinejoin="round" strokeLinecap="round"/>{coordinates.map((point) => <circle key={point.date} cx={point.x} cy={point.y} r="4" fill="#315fdc" stroke="white" strokeWidth="2"><title>{`${point.date}: ${point.ordersReceived} orders`}</title></circle>)}{coordinates.map((point, index) => points.length <= 7 || index === 0 || index === points.length - 1 || index % 5 === 0 ? <text key={point.date} x={point.x} y={height - 9} textAnchor="middle" className="fill-slate-500 text-[10px]">{new Intl.DateTimeFormat('en-PH', { month: 'short', day: 'numeric', timeZone: 'UTC' }).format(new Date(`${point.date}T00:00:00Z`))}</text> : null)}</svg>
}

export default function BranchDashboardPage({ searchParams }: { searchParams: SearchParams }) {
  return (
    <ProtectedScreen role="branch_admin" title="Dashboard" filters={searchParams}>
      <Content searchParams={searchParams} />
    </ProtectedScreen>
  )
}

async function Content({ searchParams }: { searchParams: SearchParams }) {
  const params = await searchParams
  const requestedTrend = Array.isArray(params.trend) ? params.trend[0] : params.trend
  const trendDays = requestedTrend === '30d' ? 30 : 7
  const trendLabel = `Last ${trendDays} days`
  const today = manilaDateKey()
  const reportPeriod = normalizeReportPeriod({ period: 'custom', from: shiftDate(today, -(trendDays - 1)), to: today })
  const [, dashboard, report] = await Promise.all([getBranchAdminContext(), getBranchDashboard(), getDashboardInsights(reportPeriod)])
  const cards = [
    { label: 'Active Orders', value: dashboard.counts.active, note: 'Across all active statuses', kind: 'active' as const, href: '/staff/orders?status=pending', icon: 'bg-blue-50 text-blue-700' },
    { label: 'Pending Orders', value: dashboard.counts.pending, note: 'Awaiting confirmation', kind: 'pending' as const, href: '/staff/orders?status=pending', icon: 'bg-amber-50 text-amber-700' },
    { label: 'Processing Orders', value: dashboard.counts.processing, note: 'In production', kind: 'processing' as const, href: '/staff/orders?status=processing', icon: 'bg-blue-50 text-blue-700' },
    { label: 'Ready for Claiming', value: dashboard.counts.readyForClaiming, note: 'Awaiting customer', kind: 'ready' as const, href: '/staff/orders?status=ready_for_claiming', icon: 'bg-emerald-50 text-emerald-700' },
  ]
  const statusOverview = [
    { label: 'Pending', value: report.statusCounts.pending, color: 'bg-amber-500', stroke: '#f59e0b' },
    { label: 'Confirmed', value: report.statusCounts.confirmed, color: 'bg-blue-600', stroke: '#2563eb' },
    { label: 'Processing', value: report.statusCounts.processing, color: 'bg-blue-400', stroke: '#60a5fa' },
    { label: 'Ready for Claiming', value: report.statusCounts.readyForClaiming, color: 'bg-emerald-500', stroke: '#10b981' },
    { label: 'Completed', value: report.statusCounts.completed, color: 'bg-slate-500', stroke: '#64748b' },
  ]
  const totalOrders = statusOverview.reduce((total, status) => total + status.value, 0)
  let segmentOffset = 0
  const statusSegments = statusOverview.map((status) => {
    const percentage = totalOrders === 0 ? 0 : (status.value / totalOrders) * 100
    const segment = { ...status, percentage, offset: -segmentOffset }
    segmentOffset += percentage
    return segment
  })
  const inventoryCounts = report.inventoryCounts
  const inventoryRows = [
    { label: 'In Stock', value: inventoryCounts.inStock, color: 'bg-emerald-500' },
    { label: 'Low Stock', value: inventoryCounts.lowStock, color: 'bg-amber-500' },
    { label: 'Out of Stock', value: inventoryCounts.outOfStock, color: 'bg-red-500' },
  ]
  const todayLabel = new Intl.DateTimeFormat('en-PH', { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric', timeZone: 'UTC' }).format(new Date(`${today}T00:00:00Z`))
  return <main className="px-4 py-6 sm:px-6 lg:px-8 lg:py-8"><div className="mx-auto max-w-[90rem] @container">
    <RememberSummary facts={{ 'Active orders': dashboard.counts.active, Pending: dashboard.counts.pending, Processing: dashboard.counts.processing }} />
    <header className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between"><div><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Hustle Harder, Print Smarter.</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600 sm:text-base">Here&apos;s an overview of your branch&apos;s operations today.</p></div><div className="flex min-w-52 items-center gap-3 self-start rounded-xl border border-slate-200 bg-white px-4 py-3 sm:self-auto"><span aria-hidden="true" className="grid size-10 shrink-0 place-items-center rounded-lg bg-blue-50 text-blue-700"><svg viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M8 3v4M16 3v4M3 10h18"/></svg></span><div><p className="text-sm font-bold text-[#19285f]">Today</p><p className="mt-0.5 text-xs font-medium text-slate-500">{todayLabel}</p></div></div></header>
    <section aria-labelledby="metrics-heading" className="mt-5"><h2 id="metrics-heading" className="sr-only">Order totals</h2><div className="grid gap-4 @min-[30rem]:grid-cols-2 @min-[64rem]:grid-cols-4">{cards.map((card) => <Link key={card.label} href={card.href} className="group flex min-h-32 items-center gap-4 rounded-xl border border-slate-200 bg-white px-5 py-4 outline-none transition-colors hover:border-blue-200 hover:bg-slate-50/70 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><span className={`grid size-14 shrink-0 place-items-center rounded-xl ${card.icon}`}><MetricIcon kind={card.kind} /></span><span className="min-w-0"><span className="block text-sm font-semibold text-slate-600">{card.label}</span><span className={`mt-1 block min-w-0 text-3xl font-extrabold tabular-nums [overflow-wrap:anywhere] ${card.kind === 'pending' ? 'text-amber-950' : card.kind === 'ready' ? 'text-emerald-950' : 'text-blue-950'}`}>{card.value}</span><span className="mt-0.5 block text-xs text-slate-500">{card.note}</span></span></Link>)}</div></section>
    <div className="mt-5 grid min-w-0 items-start gap-5 [&>section:last-child]:flex-col @min-[64rem]:grid-cols-[minmax(0,1.05fr)_minmax(0,0.95fr)] @min-[64rem]:items-stretch">
      <section aria-labelledby="status-overview-heading" className="@container min-w-0 rounded-xl border border-slate-200 bg-white p-5 sm:p-6"><div><h2 id="status-overview-heading" className="text-xl font-extrabold text-[#19285f]">Orders by Status</h2><p className="mt-1 text-sm text-slate-500">Distribution of your branch orders across statuses.</p></div><div className="mt-4 grid min-w-0 items-center gap-5 @min-[28rem]:grid-cols-[minmax(11rem,0.8fr)_minmax(15rem,1.2fr)]"><div className="relative mx-auto size-44" role="img" aria-label={`${totalOrders} total orders across current statuses`}><svg aria-hidden="true" viewBox="0 0 100 100" className="size-full -rotate-90"><circle cx="50" cy="50" r="39" fill="none" stroke="#e2e8f0" strokeWidth="12" />{statusSegments.map((status) => status.percentage > 0 ? <circle key={status.label} cx="50" cy="50" r="39" fill="none" pathLength="100" stroke={status.stroke} strokeWidth="12" strokeLinecap="butt" strokeDasharray={`${status.percentage} ${100 - status.percentage}`} strokeDashoffset={status.offset} /> : null)}</svg><div className="absolute inset-0 grid place-content-center text-center"><span className="text-3xl font-extrabold tabular-nums text-[#1f3177]">{totalOrders}</span><span className="mt-0.5 text-xs font-semibold text-slate-500">Total Orders</span></div></div><div className="space-y-2">{statusSegments.map((status) => <div key={status.label} className="grid grid-cols-[minmax(0,1fr)_auto_auto] items-center gap-4 rounded-lg bg-slate-50 px-3 py-2.5"><span className="flex min-w-0 items-center gap-2.5 text-sm font-semibold text-slate-700"><span aria-hidden="true" className={`size-2.5 shrink-0 rounded-full ${status.color}`} /><span className="min-w-0 [overflow-wrap:anywhere]">{status.label}</span></span><span className="font-extrabold tabular-nums text-[#1f3177]">{status.value}</span><span className="w-10 text-right text-xs font-semibold tabular-nums text-slate-500">{Math.round(status.percentage)}%</span></div>)}</div></div></section>
      <section aria-labelledby="orders-trend-heading" className="flex min-w-0 rounded-xl border border-slate-200 bg-white p-5 sm:p-6 xl:h-full xl:flex-col"><div className="flex w-full items-start justify-between gap-3"><div><h2 id="orders-trend-heading" className="text-xl font-extrabold text-[#19285f]">Orders Trend</h2><p className="mt-1 text-sm text-slate-500">Daily orders received for the past {trendDays} days.</p></div><details className="group relative shrink-0"><summary aria-label="Select Orders Trend reporting period" className="inline-flex min-h-9 cursor-pointer list-none items-center gap-2 rounded-lg border border-slate-200 bg-white px-3 text-xs font-semibold text-[#19285f] outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 [&::-webkit-details-marker]:hidden"><span>{trendLabel}</span><svg aria-hidden="true" viewBox="0 0 16 16" className="size-3.5 fill-none stroke-current stroke-[1.75] transition-transform group-open:rotate-180" strokeLinecap="round" strokeLinejoin="round"><path d="m4 6 4 4 4-4"/></svg></summary><div className="absolute right-0 z-20 mt-1.5 w-40 overflow-hidden rounded-lg border border-slate-200 bg-white p-1 shadow-lg"><Link href="/staff?trend=7d" aria-current={trendDays === 7 ? 'page' : undefined} className="flex min-h-9 items-center justify-between gap-3 rounded-md px-2.5 text-xs font-semibold text-slate-700 outline-none hover:bg-blue-50 focus-visible:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700"><span>Last 7 days</span>{trendDays === 7 ? <svg aria-hidden="true" viewBox="0 0 16 16" className="size-3.5 fill-none stroke-blue-700 stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="m3 8 3 3 7-7"/></svg> : null}</Link><Link href="/staff?trend=30d" aria-current={trendDays === 30 ? 'page' : undefined} className="flex min-h-9 items-center justify-between gap-3 rounded-md px-2.5 text-xs font-semibold text-slate-700 outline-none hover:bg-blue-50 focus-visible:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700"><span>Last 30 days</span>{trendDays === 30 ? <svg aria-hidden="true" viewBox="0 0 16 16" className="size-3.5 fill-none stroke-blue-700 stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="m3 8 3 3 7-7"/></svg> : null}</Link></div></details></div><div className="mt-5 flex min-h-60 w-full flex-1 items-center"><OrdersTrend points={report.dailySales} /></div></section>
    </div>
    <div className="mt-5 grid min-w-0 gap-5 @min-[64rem]:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
      <section aria-labelledby="recent-orders-heading" className="overflow-hidden rounded-xl border border-slate-200 bg-white"><div className="flex flex-col gap-4 border-b border-slate-200 px-4 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-5"><div><h2 id="recent-orders-heading" className="text-xl font-extrabold text-[#19285f]">Recent Active Orders</h2><p className="mt-1 text-sm leading-6 text-slate-500">Latest submitted orders across all active statuses.</p></div><Link href="/staff/orders" className="inline-flex min-h-10 shrink-0 items-center justify-center rounded-lg border border-blue-200 px-4 text-sm font-bold text-blue-700 outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">View all orders</Link></div><div className="p-4 sm:p-5">{dashboard.recentActiveOrders.length ? <BranchOrderTable orders={dashboard.recentActiveOrders} emptyMessage="No active orders yet." emptyDescription="New active orders will appear here." /> : <div className="grid min-h-40 place-items-center rounded-xl border border-dashed border-slate-300 bg-slate-50/40 px-5 py-7 text-center"><div><svg aria-hidden="true" viewBox="0 0 24 24" className="mx-auto size-9 fill-none stroke-slate-400 stroke-[1.5]" strokeLinecap="round" strokeLinejoin="round"><rect x="5" y="3" width="14" height="18" rx="2"/><path d="M9 8h6M9 12h6M9 16h4"/></svg><p className="mt-3 font-semibold text-slate-700">No active orders yet.</p></div></div>}</div></section>
      <section aria-labelledby="inventory-overview-heading" className="flex h-full flex-col rounded-xl border border-slate-200 bg-white p-5"><div><h2 id="inventory-overview-heading" className="text-xl font-extrabold text-[#19285f]">Inventory Overview</h2><p className="mt-1 text-sm leading-6 text-slate-500">Current stock status of branch inventory items.</p></div><div className="mt-4 rounded-xl border border-slate-200 bg-white p-3"><div className="flex items-center gap-4 px-1 py-1"><span aria-hidden="true" className="grid size-12 shrink-0 place-items-center rounded-xl bg-blue-50 text-blue-700"><svg viewBox="0 0 24 24" className="size-6 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="m3 7 9-4 9 4-9 4-9-4Z"/><path d="m3 7 9 4 9-4v10l-9 4-9-4V7Z"/><path d="M12 11v10"/></svg></span><div><p className="text-sm font-semibold text-slate-600">Total Items</p><p className="text-3xl font-extrabold tabular-nums text-[#1f3177]">{inventoryCounts.total}</p><p className="text-xs text-slate-500">Tracked inventory items</p></div></div><div className="mt-3 space-y-2 border-t border-slate-200 pt-3">{inventoryRows.map((item) => { const percentage = inventoryCounts.total === 0 ? 0 : (item.value / inventoryCounts.total) * 100; return <div key={item.label} className="grid grid-cols-[minmax(0,1fr)_auto_auto] items-center gap-3 rounded-lg bg-slate-50 px-3 py-2.5"><span className="flex min-w-0 items-center gap-2.5 text-sm font-semibold text-slate-700"><span aria-hidden="true" className={`size-2.5 shrink-0 rounded-full ${item.color}`} /><span className="min-w-0 [overflow-wrap:anywhere]">{item.label}</span></span><span className="font-extrabold tabular-nums text-[#1f3177]">{item.value}</span><span className="w-12 text-right text-xs font-semibold tabular-nums text-slate-500">{percentage.toFixed(1)}%</span></div> })}</div></div><div className="mt-auto pt-4"><Link href="/staff/inventory" className="inline-flex min-h-10 w-full items-center justify-between gap-3 rounded-lg border border-blue-200 bg-white px-4 text-sm font-semibold text-blue-700 outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">View Inventory<svg aria-hidden="true" viewBox="0 0 20 20" className="size-4 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="M4 10h12M11 5l5 5-5 5"/></svg></Link></div></section>
    </div>
  </div></main>
}
