import Link from 'next/link'

import { BranchOrderTable } from '../../components/staff/branch-order-table'
import { getBranchAdminContext, getBranchDashboard } from '../../lib/staff/branch-admin-workspace'

function MetricIcon({ kind }: { kind: 'active' | 'pending' | 'processing' | 'ready' }) {
  const paths = {
    active: <><rect x="4" y="3" width="16" height="18" rx="2"/><path d="M8 8h8M8 12h8M8 16h5"/></>,
    pending: <><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></>,
    processing: <><path d="M4 7h16M4 12h16M4 17h10"/><path d="m17 15 3 3-3 3"/></>,
    ready: <><path d="M4 13h16l-2 8H6l-2-8Z"/><path d="M8 13V8a4 4 0 0 1 8 0v5M9 17l2 2 4-4"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-7 fill-none stroke-current stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round">{paths[kind]}</svg>
}

export default async function BranchDashboardPage() {
  const [context, dashboard] = await Promise.all([getBranchAdminContext(), getBranchDashboard()])
  const cards = [
    { label: 'Active Orders', value: dashboard.counts.active, note: 'Across active statuses', kind: 'active' as const, href: '/staff/orders?status=pending' },
    { label: 'Pending', value: dashboard.counts.pending, note: 'Awaiting confirmation', kind: 'pending' as const, href: '/staff/orders?status=pending' },
    { label: 'Processing', value: dashboard.counts.processing, note: 'In production', kind: 'processing' as const, href: '/staff/orders?status=processing' },
    { label: 'Ready for Claiming', value: dashboard.counts.readyForClaiming, note: 'Awaiting customer', kind: 'ready' as const, href: '/staff/orders?status=ready_for_claiming' },
  ]
  return <main className="px-4 py-7 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto max-w-7xl">
    <header className="flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between"><div><p className="text-sm font-bold uppercase tracking-[0.15em] text-teal-700">{context.branch.name}</p><h1 className="mt-2 text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Branch Dashboard</h1><p className="mt-2 max-w-2xl text-slate-600">A current operational view of orders assigned to your branch.</p></div><Link href="/staff/orders" className="inline-flex min-h-11 items-center justify-center rounded-lg bg-[#315fdc] px-5 font-bold text-white hover:bg-[#2449b5]">View all orders</Link></header>
    <section aria-labelledby="metrics-heading" className="mt-8"><h2 id="metrics-heading" className="sr-only">Order totals</h2><div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">{cards.map((card) => <Link key={card.label} href={card.href} className="group rounded-2xl border border-slate-200 bg-white p-5 shadow-sm transition hover:-translate-y-0.5 hover:border-blue-300 hover:shadow-md"><div className="flex items-start justify-between"><div><p className="text-sm font-semibold text-slate-600">{card.label}</p><p className="mt-2 text-3xl font-extrabold text-[#1f3177]">{card.value}</p><p className="mt-1 text-xs text-slate-500">{card.note}</p></div><span className="grid size-12 place-items-center rounded-xl bg-[#eaf1ff] text-[#315fdc] group-hover:bg-[#315fdc] group-hover:text-white"><MetricIcon kind={card.kind} /></span></div></Link>)}</div></section>
    <section aria-labelledby="overview-heading" className="mt-8 rounded-2xl border border-slate-200 bg-white p-4 shadow-sm sm:p-6"><div className="mb-5 flex items-center justify-between gap-4"><div><h2 id="overview-heading" className="text-xl font-extrabold text-[#19285f]">Active Order Overview</h2><p className="mt-1 text-sm text-slate-500">The 10 most recently submitted active orders. This is not queue priority.</p></div><Link href="/staff/orders" className="shrink-0 text-sm font-bold text-blue-600 hover:underline">View all</Link></div><BranchOrderTable orders={dashboard.recentActiveOrders} emptyMessage="No active orders for this branch." /></section>
  </div></main>
}
