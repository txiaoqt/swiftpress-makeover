import { BulkOrderBadge } from '../../../components/order/bulk-order-badge'
import Link from '@/web/link'

import { StandardOrderAction } from '../../../components/staff/standard-order-action'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { parseTarpaulinQueue, type TarpaulinQueueRow } from '../../../lib/order/registered-customer-tarpaulin'
import { readableOrderStatus } from '../../../lib/order/registered-customer-orders'
import { formatStaffDate } from '../../../lib/staff/branch-admin-workspace'
import { markTarpaulinReadyAction, startTarpaulinOrderAction } from './actions'

type SectionKind = 'production' | 'queue' | 'ready'

function WorkflowIcon({ kind, className = 'size-5' }: { kind: SectionKind; className?: string }) {
  if (kind === 'production') return <svg aria-hidden="true" viewBox="0 0 24 24" className={`${className} fill-none stroke-current stroke-[1.8]`} strokeLinecap="round" strokeLinejoin="round"><path d="M14.7 6.3a4 4 0 0 0-5-5L12 3.6 9.6 6 7.3 3.7a4 4 0 0 0 5 5L20 16.4a2.1 2.1 0 0 1-3 3L9.3 11.7a4 4 0 0 0-5-5L6.6 9 4.2 11.4 1.9 9.1a4 4 0 0 0 5 5"/></svg>
  if (kind === 'queue') return <svg aria-hidden="true" viewBox="0 0 24 24" className={`${className} fill-none stroke-current stroke-[1.8]`} strokeLinecap="round" strokeLinejoin="round"><path d="M9 6h11M9 12h11M9 18h11"/><circle cx="4" cy="6" r="1"/><circle cx="4" cy="12" r="1"/><circle cx="4" cy="18" r="1"/></svg>
  return <svg aria-hidden="true" viewBox="0 0 24 24" className={`${className} fill-none stroke-current stroke-[1.8]`} strokeLinecap="round" strokeLinejoin="round"><path d="M4 13h16l-2 8H6l-2-8Z"/><path d="M8 13V8a4 4 0 0 1 8 0v5M9 17l2 2 4-4"/></svg>
}

function artworkState(order: TarpaulinQueueRow) {
  if (!order.artwork.configuration.layout_design) return 'Print-ready artwork'
  if (order.artwork.approved_at) return 'Artwork approved'
  if (order.artwork.changes_requested_at) return 'Changes requested'
  return order.artwork.version ? 'Awaiting customer review' : 'Awaiting staff revision'
}

function OrderCard({ order }: { order: TarpaulinQueueRow }) {
  const config = order.artwork.configuration
  const inventoryReady = order.inventory.every((item) => item.sufficient)
  const artworkReady = order.artwork.production_ready

  return <article className="min-w-0 rounded-xl border border-slate-200 bg-white p-4 shadow-sm sm:p-5">
    <div className="flex min-w-0 flex-col gap-4 xl:flex-row xl:items-start">
      {order.status === 'confirmed' && order.position ? <div className="flex size-11 shrink-0 flex-col items-center justify-center rounded-lg bg-slate-100 text-[#19285f]" aria-label={`Queue position ${order.position}`}><span className="text-[10px] font-bold uppercase leading-none text-slate-500">Queue</span><strong className="mt-0.5 leading-none">#{order.position}</strong></div> : null}
      <div className="min-w-0 flex-1">
        <div className="flex min-w-0 flex-wrap items-center gap-2"><h3 className="break-all text-lg font-extrabold text-[#19285f]">{order.order_reference}</h3><BulkOrderBadge type="registered" service="tarpaulin_printing" quantity={order.artwork.configuration.quantity}/><span className="rounded-md bg-blue-50 px-2.5 py-1 text-xs font-semibold text-blue-800">{readableOrderStatus(order.status)}</span></div>
        <p className="mt-2 break-words text-sm font-semibold text-slate-800">{order.customer_name}</p>
      </div>
      <div className="flex shrink-0 flex-col-reverse gap-3 sm:flex-row xl:flex-col-reverse xl:items-stretch">
        <Link href={`/staff/tarpaulin/${order.id}`} prefetch={false} className="inline-flex min-h-10 items-center justify-center rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-blue-700 outline-none transition hover:border-blue-300 hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">View order <span aria-hidden="true" className="ml-2">→</span></Link>
        {order.status === 'confirmed' && artworkReady && inventoryReady ? <StandardOrderAction action={startTarpaulinOrderAction} orderId={order.id} serviceCode="tarpaulin_printing" label="Start Processing" /> : order.status === 'processing' ? <StandardOrderAction action={markTarpaulinReadyAction} orderId={order.id} serviceCode="tarpaulin_printing" label="Mark Ready for Claiming" /> : null}
      </div>
    </div>
    <dl className="mt-4 grid gap-x-6 gap-y-3 border-t border-slate-200 pt-4 text-sm sm:grid-cols-2 lg:grid-cols-4"><div><dt className="text-xs font-medium text-slate-500">Requested size</dt><dd className="mt-0.5 font-semibold text-slate-800">{config.requested_width_ft} × {config.requested_height_ft} ft</dd></div><div><dt className="text-xs font-medium text-slate-500">Material</dt><dd className="mt-0.5 break-words font-semibold text-slate-800">{config.material_name_snapshot}</dd></div><div><dt className="text-xs font-medium text-slate-500">Quantity</dt><dd className="mt-0.5 font-semibold text-slate-800">{config.quantity}</dd></div><div><dt className="text-xs font-medium text-slate-500">Production window</dt><dd className="mt-0.5 font-semibold text-slate-800">{order.estimate.status === 'available' && order.estimate.earliest_ready_at ? `${formatStaffDate(order.estimate.earliest_ready_at)} to ${formatStaffDate(order.estimate.latest_ready_at ?? order.estimate.earliest_ready_at)}` : 'Unavailable'}</dd></div></dl>
    <div className="mt-4 flex flex-wrap gap-2 border-t border-slate-200 pt-4"><span className={`rounded-md px-2.5 py-1 text-xs font-semibold ${artworkReady ? 'bg-teal-50 text-teal-800' : 'bg-amber-50 text-amber-800'}`}>Artwork: {artworkState(order)}</span><span className={`rounded-md px-2.5 py-1 text-xs font-semibold ${inventoryReady ? 'bg-teal-50 text-teal-800' : 'bg-red-50 text-red-800'}`}>{inventoryReady ? 'Inventory ready' : 'Inventory attention required'}</span></div>
  </article>
}

function WorkflowSection({ title, description, orders, emptyTitle, emptyHelp, kind }: { title: string; description: string; orders: TarpaulinQueueRow[]; emptyTitle: string; emptyHelp: string; kind: SectionKind }) {
  const headingId = `tarpaulin-${kind}-heading`
  const accent = kind === 'queue' ? 'bg-blue-50 text-blue-700' : 'bg-teal-50 text-teal-700'
  return <section aria-labelledby={headingId} className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
    <div className="mb-4 flex items-start gap-3"><span className={`grid size-10 shrink-0 place-items-center rounded-lg ${accent}`}><WorkflowIcon kind={kind} /></span><div className="min-w-0 flex-1"><div className="flex flex-wrap items-center gap-2"><h2 id={headingId} className="text-xl font-extrabold text-[#19285f]">{title}</h2><span className="inline-flex min-w-6 justify-center rounded-md bg-slate-100 px-2 py-0.5 text-xs font-bold tabular-nums text-slate-600" aria-label={`${orders.length} orders`}>{orders.length}</span></div><p className="mt-1 text-sm text-slate-600">{description}</p></div></div>
    {orders.length ? <div className="grid gap-3">{orders.map((order) => <OrderCard key={order.id} order={order} />)}</div> : <div className="grid min-h-36 place-items-center rounded-xl border border-dashed border-slate-300 bg-slate-50/40 px-5 py-6 text-center"><div><span className={`mx-auto grid size-10 place-items-center rounded-full ${accent}`}><WorkflowIcon kind={kind} className="size-5" /></span><p className="mt-3 text-sm font-semibold text-slate-700">{emptyTitle}</p><p className="mt-1 text-xs text-slate-500">{emptyHelp}</p></div></div>}
  </section>
}

export default async function TarpaulinOperationsPage() {
  const { supabase } = await requireBranchAdmin()
  const result = await supabase.rpc('get_branch_tarpaulin_queue')
  const orders = result.error ? null : parseTarpaulinQueue(result.data)
  if (!orders) throw new Error('SwiftPress could not load the Tarpaulin queue.')

  const current = orders.filter((order) => order.status === 'processing')
  const queue = orders.filter((order) => order.status === 'confirmed')
  const ready = orders.filter((order) => order.status === 'ready_for_claiming')
  const capacityUsed = current.length > 0 ? 1 : 0
  const capacityAvailable = 1 - capacityUsed
  const utilization = capacityUsed * 100

  return <main className="min-h-screen min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-[90rem]">
    <header className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between"><div><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Tarpaulin Operations</h1><p className="mt-2 text-slate-600">Manage the dedicated Tarpaulin production lane.</p></div><Link href="/staff/inventory" className="inline-flex min-h-11 shrink-0 items-center justify-center gap-2 self-start rounded-lg border border-teal-200 bg-teal-50/70 px-4 text-sm font-semibold text-[#123f5b] outline-none transition hover:border-teal-300 hover:bg-teal-100/70 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 sm:self-auto"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-[18px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="m4 7 8-4 8 4-8 4-8-4Z"/><path d="m4 7v10l8 4 8-4V7M12 11v10"/></svg>View Inventory</Link></header>

    <section aria-label="Tarpaulin operations summary" className="mt-6 overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm"><div className="grid lg:grid-cols-[minmax(0,1fr)_17rem]">
      <div className="p-5 sm:p-6"><div className="flex items-center gap-3"><span className="grid size-10 shrink-0 place-items-center rounded-lg bg-blue-50 text-blue-700"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M4 17V7M9 17V4M14 17v-6M19 17V8M3 20h18"/></svg></span><div><h2 className="text-lg font-extrabold text-[#19285f]">Production Capacity</h2><p className="mt-0.5 text-sm text-slate-500">Dedicated Tarpaulin lane (1 at a time).</p></div></div><div className="mt-5 flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between"><p className="text-3xl font-extrabold tabular-nums text-[#1f3177]">{capacityUsed} / 1<span className="ml-2 text-sm font-semibold text-slate-600">in production</span></p><div className="flex gap-5 text-sm sm:text-right"><p><strong className="block font-extrabold tabular-nums text-teal-700">{capacityAvailable}</strong><span className="text-slate-500">available</span></p><p><strong className="block font-extrabold tabular-nums text-[#1f3177]">{utilization}%</strong><span className="text-slate-500">utilized</span></p></div></div><div className="mt-4 h-2.5 overflow-hidden rounded-full bg-slate-100" role="progressbar" aria-label="Tarpaulin production capacity utilization" aria-valuemin={0} aria-valuemax={1} aria-valuenow={capacityUsed} aria-valuetext={`${capacityUsed} of 1 Tarpaulin production positions in use`}><div className="h-full rounded-full bg-[#315fdc]" style={{ width: `${utilization}%` }} /></div></div>
      <div className="border-t border-slate-200 p-5 sm:p-6 lg:border-l lg:border-t-0"><div className="flex items-center gap-3"><span className="grid size-10 shrink-0 place-items-center rounded-lg bg-blue-50 text-blue-700"><WorkflowIcon kind="queue" /></span><h2 className="text-lg font-extrabold text-[#19285f]">Tarpaulin Queue</h2></div><strong className="mt-5 block text-4xl font-extrabold tabular-nums text-[#1f3177]">{queue.length}</strong><p className="mt-1 text-sm leading-5 text-slate-600">confirmed {queue.length === 1 ? 'order' : 'orders'}<br className="hidden lg:block" /> waiting</p></div>
    </div></section>

    <div className="mt-8 grid gap-8">
      <WorkflowSection title="Current Production" description="Tarpaulin order currently being produced." orders={current} emptyTitle="No Tarpaulin order is currently in production." emptyHelp="Production will appear here when an order is being processed." kind="production" />
      <WorkflowSection title="Tarpaulin Queue" description="Confirmed orders waiting for production." orders={queue} emptyTitle="No Tarpaulin orders are waiting." emptyHelp="Confirmed orders will appear here in queue order." kind="queue" />
      <WorkflowSection title="Ready for Claiming" description="Completed production awaiting customer verification and release." orders={ready} emptyTitle="No Tarpaulin orders are ready for claiming." emptyHelp="Completed production will appear here." kind="ready" />
    </div>
  </div></main>
}
