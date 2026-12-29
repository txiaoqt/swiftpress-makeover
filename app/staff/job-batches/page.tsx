import { ProtectedScreen } from '@/components/layout/protected-screen'
import { RememberSummary } from '@/components/layout/screen-preview'
import Link from '@/web/link'

import { ClickableOrderRow } from '../../../components/staff/clickable-order-row'
import { buildSuggestedBatches, getStandardOperations } from '../../../lib/staff/standard-operations'

export default function JobBatchesPage() {
  return (
    <ProtectedScreen role="branch_admin" title="Job Batches">
      <Content />
    </ProtectedScreen>
  )
}

async function Content() {
  const confirmed = (await getStandardOperations()).filter((order) => order.status === 'confirmed')
  const batches = buildSuggestedBatches(confirmed)
  const pages = batches.filter((batch) => batch.workloadUnit !== 'pieces' && batch.workload !== null).reduce((sum, batch) => sum + (batch.workload ?? 0), 0)
  const pieces = batches.filter((batch) => batch.workloadUnit === 'pieces').reduce((sum, batch) => sum + (batch.workload ?? 0), 0)
  return <main className="min-h-screen min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-[90rem]">
    <RememberSummary facts={{ 'Confirmed orders': confirmed.length, Groups: batches.length }} />
    <header><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Job Batches</h1><p className="mt-2 text-slate-600">Groups Confirmed orders by shared locked print specifications to help staff sequence jobs efficiently.</p></header>
    <aside className="mt-6 rounded border border-teal-400 bg-teal-50 px-4 py-3 text-sm text-teal-950"><strong>Advisory only.</strong> Suggestions do not change queue position or priority, persist a batch, or send files to a printer. Open and process each order individually.</aside>
    <section aria-label="Batch totals" className="mt-7 grid gap-4 sm:grid-cols-3">
      <div className="rounded-xl border border-slate-300 bg-white p-5"><p className="text-xs text-slate-600">Total Confirmed Orders</p><p className="mt-1 text-2xl font-bold text-[#1f3177]">{confirmed.length}</p><p className="mt-2 text-xs text-slate-500">Across all suggestions</p></div>
      <div className="rounded-xl border border-slate-300 bg-white p-5"><p className="text-xs text-slate-600">Total Groups</p><p className="mt-1 text-2xl font-bold text-[#1f3177]">{batches.length}</p><p className="mt-2 text-xs text-slate-500">Suggested batches</p></div>
      <div className="rounded-xl border border-slate-300 bg-white p-5"><p className="text-xs text-slate-600">Available Workload</p><p className="mt-1 text-xl font-bold text-[#1f3177]">{pages ? `${pages} pages` : '—'}{pages && pieces ? ' · ' : ''}{pieces ? `${pieces} pieces` : ''}</p><p className="mt-2 text-xs text-slate-500">Only safely persisted metrics</p></div>
    </section>
    <p className="mt-6 text-sm font-semibold text-blue-600">Open a group to view its orders.</p>
    {batches.length ? <section aria-label="Suggested job batches" className="mt-5 grid items-start gap-6 lg:grid-cols-2">{batches.map((batch, index) => <details key={batch.id} className="group overflow-hidden rounded-xl border border-blue-200 bg-white shadow-sm">
      <summary className="cursor-pointer list-none p-4 outline-none focus-visible:ring-2 focus-visible:ring-blue-600"><div className="flex items-start justify-between gap-3"><div><h2 className="text-lg font-bold text-slate-950">{batch.label}</h2><span className="mt-1 inline-flex rounded-full bg-teal-50 px-2.5 py-1 text-xs font-bold text-teal-700">Batch {index + 1}</span></div><span aria-hidden="true" className="mt-1 text-xl transition group-open:rotate-180">⌄</span></div><div className="mt-3 flex gap-6 text-sm text-slate-500"><span>{batch.orders.length} {batch.orders.length === 1 ? 'order' : 'orders'}</span>{batch.workload !== null ? <span>{batch.workload} {batch.workloadUnit}</span> : null}</div></summary>
      <div className="border-t border-blue-200"><table className="w-full table-fixed text-left text-sm"><thead className="bg-slate-50 text-xs text-slate-600"><tr><th className="w-[31%] px-4 py-3">Order</th><th className="w-[45%] px-4 py-3">Customer</th><th className="w-[24%] px-4 py-3">Queue</th></tr></thead><tbody className="divide-y divide-slate-200">{batch.orders.slice(0, 4).map((order) => <ClickableOrderRow key={order.id} href={`/staff/orders/${order.id}`} accessibleLabel={`Open order ${order.orderReference}`}><td className="truncate px-4 py-3 font-semibold text-[#19285f]" title={order.orderReference}>{order.orderReference}</td><td className="truncate px-4 py-3" title={order.customerDisplayName}>{order.customerDisplayName}</td><td className="truncate px-4 py-3" title={order.position ? `Queue #${order.position}` : 'Queue position unavailable'}>{order.position ? `#${order.position}` : '—'}</td></ClickableOrderRow>)}</tbody></table><div className="border-t border-slate-200 px-4 py-3"><Link href={`/staff/job-batches/${encodeURIComponent(batch.id)}`} prefetch={false} className="inline-flex min-h-10 items-center rounded-lg px-2 font-bold text-blue-700 outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">View all orders →</Link></div></div>
    </details>)}</section> : <p className="mt-5 rounded-xl border border-dashed border-slate-300 bg-white p-12 text-center text-slate-600">No Confirmed Standard orders are available for advisory batching.</p>}
  </div></main>
}
