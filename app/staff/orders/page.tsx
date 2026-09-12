import Link from 'next/link'

import { BranchOrderTable } from '../../../components/staff/branch-order-table'
import { getBranchAdminContext, getBranchOrders, normalizeOrderType, normalizePage, normalizeSearch, normalizeService, normalizeStatus, serviceLabels, staffStatuses, type StaffStatus } from '../../../lib/staff/branch-admin-workspace'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

function queryString(values: Record<string, string | number | null | undefined>) {
  const params = new URLSearchParams()
  Object.entries(values).forEach(([key, value]) => { if (value !== null && value !== undefined && value !== '') params.set(key, String(value)) })
  return params.toString()
}

const statusLabels: Record<StaffStatus, string> = { pending: 'Pending', confirmed: 'Confirmed', processing: 'Processing', ready_for_claiming: 'Ready for Claiming', completed: 'Completed' }

export default async function BranchOrdersPage({ searchParams }: { searchParams: SearchParams }) {
  const raw = await searchParams
  const filters = { status: normalizeStatus(raw.status), service: normalizeService(raw.service), orderType: normalizeOrderType(raw.type), search: normalizeSearch(raw.q), page: normalizePage(raw.page) }
  const [context, orders] = await Promise.all([getBranchAdminContext(), getBranchOrders(filters)])
  const base = { status: filters.status, service: filters.service, type: filters.orderType, q: filters.search }
  return <main className="px-4 py-7 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto max-w-7xl">
    <header><p className="text-sm font-bold uppercase tracking-[0.15em] text-teal-700">{context.branch.name}</p><h1 className="mt-2 text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Orders</h1><p className="mt-2 text-slate-600">Search, filter, and review orders assigned to your branch.</p></header>
    <section aria-label="Order filters" className="mt-7 space-y-5"><nav aria-label="Order status" className="grid grid-cols-2 gap-2 sm:grid-cols-3 xl:grid-cols-5">{staffStatuses.map((status) => <Link key={status} href={`/staff/orders?${queryString({ ...base, status, page: 1 })}`} aria-current={filters.status === status ? 'page' : undefined} className={`flex min-h-11 items-center justify-center rounded-lg px-3 text-center text-sm font-bold ${filters.status === status ? 'border border-teal-500 bg-white text-teal-700 shadow-sm' : 'bg-[#e3f3f0] text-teal-700 hover:bg-[#d3ece7]'}`}>{statusLabels[status]}</Link>)}</nav>
      <form method="get" className="grid gap-3 rounded-2xl border border-slate-200 bg-white p-4 shadow-sm md:grid-cols-[1fr_1fr_2fr_auto]"><input type="hidden" name="status" value={filters.status}/><label className="text-sm font-bold text-slate-700">Service<select name="service" defaultValue={filters.service ?? ''} className="mt-1 block min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 font-normal"><option value="">All services</option>{Object.entries(serviceLabels).map(([code, label]) => <option key={code} value={code}>{label}</option>)}</select></label><label className="text-sm font-bold text-slate-700">Customer type<select name="type" defaultValue={filters.orderType ?? ''} className="mt-1 block min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 font-normal"><option value="">All types</option><option value="registered">Registered</option><option value="walk_in">Walk-in</option></select></label><label className="text-sm font-bold text-slate-700">Search<input name="q" defaultValue={filters.search} maxLength={100} placeholder="Order reference or customer name" className="mt-1 block min-h-11 w-full rounded-lg border border-slate-300 px-3 font-normal"/></label><button className="min-h-11 self-end rounded-lg bg-[#315fdc] px-5 font-bold text-white hover:bg-[#2449b5]">Apply</button></form>
    </section>
    <section aria-labelledby="orders-table-heading" className="mt-6 rounded-2xl border border-slate-200 bg-white p-3 shadow-sm sm:p-5"><div className="mb-4 flex flex-wrap items-end justify-between gap-3"><div><h2 id="orders-table-heading" className="text-xl font-extrabold text-[#19285f]">{statusLabels[filters.status]} orders</h2><p className="mt-1 text-sm text-slate-500">{orders.totalCount} result{orders.totalCount === 1 ? '' : 's'} · {filters.status === 'completed' ? 'Most recently completed first' : 'Oldest submitted first'}</p><p className="mt-1 max-w-2xl text-xs text-slate-500">Queue / Lane shows the order’s production lane and its active queue position when one applies; submission time alone does not determine production priority.</p></div>{filters.service || filters.orderType || filters.search ? <Link href={`/staff/orders?status=${filters.status}`} className="text-sm font-bold text-blue-600 hover:underline">Clear filters</Link> : null}</div><BranchOrderTable orders={orders.items} emptyMessage="No orders match these filters." />
      {orders.totalPages > 1 ? <nav aria-label="Order pages" className="mt-5 flex items-center justify-between"><Link aria-disabled={orders.currentPage <= 1} href={`/staff/orders?${queryString({ ...base, page: Math.max(1, orders.currentPage - 1) })}`} className={`rounded-lg border px-4 py-2 text-sm font-bold ${orders.currentPage <= 1 ? 'pointer-events-none opacity-40' : 'border-slate-300 hover:bg-slate-50'}`}>Previous</Link><span className="text-sm text-slate-600">Page {orders.currentPage} of {orders.totalPages}</span><Link aria-disabled={orders.currentPage >= orders.totalPages} href={`/staff/orders?${queryString({ ...base, page: Math.min(orders.totalPages, orders.currentPage + 1) })}`} className={`rounded-lg border px-4 py-2 text-sm font-bold ${orders.currentPage >= orders.totalPages ? 'pointer-events-none opacity-40' : 'border-slate-300 hover:bg-slate-50'}`}>Next</Link></nav> : null}
    </section>
  </div></main>
}
