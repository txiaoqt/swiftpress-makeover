import Link from 'next/link'
import { notFound } from 'next/navigation'

import { ClickableOrderRow } from '../../../../components/staff/clickable-order-row'
import { formatStaffDate } from '../../../../lib/staff/branch-admin-workspace'
import { buildSuggestedBatches, getStandardOperations } from '../../../../lib/staff/standard-operations'

export default async function JobBatchDetailPage({ params }: { params: Promise<{ batchId: string }> }) {
  const { batchId } = await params
  const confirmed = (await getStandardOperations()).filter((order) => order.status === 'confirmed')
  const batches = buildSuggestedBatches(confirmed)
  const batchIndex = batches.findIndex((candidate) => candidate.id === batchId || encodeURIComponent(candidate.id) === batchId)

  if (batchIndex === -1) notFound()

  const batch = batches[batchIndex]
  const orderCount = batch.orders.length

  return <main className="min-h-screen min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-[90rem]">
    <Link href="/staff/job-batches" prefetch={false} className="inline-flex min-h-10 items-center rounded-lg px-2 font-bold text-blue-700 outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">← Back to Job Batches</Link>
    <header className="mt-5 rounded-xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6"><h1 className="text-2xl font-extrabold tracking-tight text-[#19285f] sm:text-3xl">{batch.label}</h1><div className="mt-3 flex flex-wrap items-center gap-3 text-sm"><span className="inline-flex rounded-full bg-teal-50 px-2.5 py-1 font-bold text-teal-700">Batch {batchIndex + 1}</span><span className="text-slate-600">{orderCount} {orderCount === 1 ? 'order' : 'orders'}</span>{batch.workload !== null ? <span className="text-slate-600">{batch.workload} {batch.workloadUnit}</span> : null}</div></header>
    <aside className="mt-5 rounded-xl border border-teal-300 bg-teal-50 p-5 text-sm leading-6 text-teal-950"><h2 className="font-extrabold">Suggested sequence</h2><p className="mt-1">Process these {orderCount} {orderCount === 1 ? 'order' : 'orders'} in this {batch.label} group in queue order. {batch.workload !== null ? `Combined workload: ${batch.workload} ${batch.workloadUnit}. ` : ''}Open each order to review its locked production details before processing. This advisory batch does not change queue priority.</p></aside>
    <section aria-labelledby="batch-orders-heading" className="mt-7"><div className="flex items-end justify-between gap-4"><div><h2 id="batch-orders-heading" className="text-xl font-extrabold text-[#19285f]">Batch orders</h2><p className="mt-1 text-sm text-slate-600">Complete current membership for this advisory group.</p></div><p className="text-sm font-semibold text-slate-500">{orderCount} total</p></div>
      <div className="mt-4 overflow-x-auto rounded-xl border border-slate-200 bg-white"><table className="w-full min-w-[760px] text-left text-sm"><thead className="border-b border-slate-200 bg-slate-50 text-xs uppercase tracking-wide text-slate-600"><tr><th className="px-4 py-3">Queue</th><th className="px-4 py-3">Order</th><th className="px-4 py-3">Customer</th><th className="px-4 py-3">Type</th><th className="px-4 py-3">ETC</th></tr></thead><tbody className="divide-y divide-slate-200">{batch.orders.map((order) => <ClickableOrderRow key={order.id} href={`/staff/orders/${order.id}`} accessibleLabel={`Open order ${order.orderReference}`}><td className="px-4 py-3 font-semibold text-slate-700">{order.position ? `#${order.position}` : '—'}</td><td className="px-4 py-3 font-bold text-[#19285f]">{order.orderReference}</td><td className="px-4 py-3"><span className="block max-w-64 truncate" title={order.customerDisplayName}>{order.customerDisplayName}</span></td><td className="px-4 py-3">{order.orderType === 'walk_in' ? 'Walk-in' : 'Registered'}</td><td className="whitespace-nowrap px-4 py-3 text-xs text-slate-600">{order.earliestReadyAt ? formatStaffDate(order.earliestReadyAt) : 'Unavailable'}</td></ClickableOrderRow>)}</tbody></table></div>
    </section>
  </div></main>
}
