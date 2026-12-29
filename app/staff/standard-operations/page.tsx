import { ProtectedScreen } from '@/components/layout/protected-screen'
import { RememberSummary } from '@/components/layout/screen-preview'
import { BulkOrderBadge } from '../../../components/order/bulk-order-badge'
import Link from '@/web/link'

import { StandardOrderAction } from '../../../components/staff/standard-order-action'
import { formatStaffDate } from '../../../lib/staff/branch-admin-workspace'
import { getStandardCapacity, getStandardOperations, type StandardOperationOrder } from '../../../lib/staff/standard-operations'
import { markStandardOrderReadyAction, startStandardOrderAction } from './actions'

type SectionKind = 'production' | 'queue' | 'ready'

function SectionIcon({ kind, className = 'size-5' }: { kind: SectionKind; className?: string }) {
  if (kind === 'production') return <svg aria-hidden="true" viewBox="0 0 24 24" className={`${className} fill-none stroke-current stroke-[1.8]`} strokeLinecap="round" strokeLinejoin="round"><path d="M14.7 6.3a4 4 0 0 0-5-5L12 3.6 9.6 6 7.3 3.7a4 4 0 0 0 5 5L20 16.4a2.1 2.1 0 0 1-3 3L9.3 11.7a4 4 0 0 0-5-5L6.6 9 4.2 11.4 1.9 9.1a4 4 0 0 0 5 5"/></svg>
  if (kind === 'queue') return <svg aria-hidden="true" viewBox="0 0 24 24" className={`${className} fill-none stroke-current stroke-[1.8]`} strokeLinecap="round" strokeLinejoin="round"><path d="M9 6h11M9 12h11M9 18h11"/><circle cx="4" cy="6" r="1"/><circle cx="4" cy="12" r="1"/><circle cx="4" cy="18" r="1"/></svg>
  return <svg aria-hidden="true" viewBox="0 0 24 24" className={`${className} fill-none stroke-current stroke-[1.8]`} strokeLinecap="round" strokeLinejoin="round"><path d="M4 13h16l-2 8H6l-2-8Z"/><path d="M8 13V8a4 4 0 0 1 8 0v5M9 17l2 2 4-4"/></svg>
}

function WorkSummary({ order }: { order: StandardOperationOrder }) {
  if ((order.serviceCode === 'bw_print' || order.serviceCode === 'colored_print') && order.printablePages !== null) {
    return <>{order.printablePages * order.quantity} printed pages{order.blankPages ? ` · ${order.blankPages * order.quantity} blank pages excluded` : ''}</>
  }
  if (order.serviceCode === 'photo_print') return <>{order.quantity} {order.quantity === 1 ? 'piece' : 'pieces'}</>
  return <>{order.totalPages ? `${order.totalPages * order.quantity} pages` : `${order.quantity} copies`}</>
}

function OrderCard({ order }: { order: StandardOperationOrder }) {
  return <article className="min-w-0 rounded-xl border border-slate-200 bg-white p-4 shadow-sm sm:p-5">
    <div className="flex min-w-0 flex-col gap-4 sm:flex-row sm:items-start">
      {order.status === 'confirmed' && order.position ? <div className="flex size-11 shrink-0 flex-col items-center justify-center rounded-lg bg-slate-100 text-[#19285f]" aria-label={`Queue position ${order.position}`}><span className="text-[10px] font-bold uppercase leading-none text-slate-500">Queue</span><strong className="mt-0.5 text-base leading-none">#{order.position}</strong></div> : null}
      <div className="min-w-0 flex-1">
        <div className="flex min-w-0 flex-wrap items-center gap-2"><h3 className="break-all text-base font-extrabold text-[#19285f]">{order.orderReference}</h3><BulkOrderBadge type={order.orderType} service={order.serviceCode} quantity={order.quantity}/><span className="rounded-md bg-blue-50 px-2.5 py-1 text-xs font-semibold text-blue-800">{order.serviceDisplayName}</span><span className={`rounded-md px-2.5 py-1 text-xs font-semibold ${order.orderType === 'walk_in' ? 'bg-teal-50 text-teal-800' : 'bg-slate-100 text-slate-700'}`}>{order.orderType === 'walk_in' ? 'Walk-in' : 'Registered'}</span></div>
        <p className="mt-2 break-words text-sm font-semibold text-slate-800">{order.customerDisplayName}</p>
        <p className="mt-1 break-words text-sm text-slate-500"><WorkSummary order={order} />{order.paperSize ? ` · ${order.paperSize.toUpperCase()}` : ''}{order.paperStockDisplayName ? ` · ${order.paperStockDisplayName}` : ''}</p>
        {order.earliestReadyAt ? <p className="mt-1 text-xs text-slate-500">Estimated completion: {formatStaffDate(order.earliestReadyAt)}</p> : null}
      </div>
    </div>
    <div className="mt-4 flex flex-col-reverse gap-3 border-t border-slate-100 pt-4 sm:flex-row sm:items-start sm:justify-end">
      <Link href={`/staff/orders/${order.id}`} prefetch={false} className="inline-flex min-h-10 items-center justify-center rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-blue-700 outline-none transition hover:border-blue-300 hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">View order <span aria-hidden="true" className="ml-2">→</span></Link>
      {order.status === 'confirmed' && order.standardQueue?.canStartNow ? <StandardOrderAction action={startStandardOrderAction} orderId={order.id} serviceCode={order.serviceCode} label="Start Processing" /> : order.status === 'confirmed' ? <p className="self-center rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-950">{order.standardQueue?.startBlockReason === 'capacity_full' ? 'Waiting for a Standard production slot.' : 'Waiting for earlier eligible order(s).'}</p> : order.status === 'processing' ? <StandardOrderAction action={markStandardOrderReadyAction} orderId={order.id} serviceCode={order.serviceCode} label="Mark Ready for Claiming" /> : null}
    </div>
  </article>
}

function Section({ title, description, orders, emptyTitle, emptyHelp, kind }: { title: string; description: string; orders: StandardOperationOrder[]; emptyTitle: string; emptyHelp: string; kind: SectionKind }) {
  const headingId = `${title.toLowerCase().replaceAll(' ', '-')}-heading`
  const accent = kind === 'queue' ? 'bg-blue-50 text-blue-700' : 'bg-teal-50 text-teal-700'
  return <section aria-labelledby={headingId} className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
    <div className="mb-4 flex items-start gap-3"><span className={`grid size-10 shrink-0 place-items-center rounded-lg ${accent}`}><SectionIcon kind={kind} /></span><div className="min-w-0 flex-1"><div className="flex flex-wrap items-center gap-2"><h2 id={headingId} className="text-xl font-extrabold text-[#19285f]">{title}</h2><span className="inline-flex min-w-6 justify-center rounded-md bg-slate-100 px-2 py-0.5 text-xs font-bold tabular-nums text-slate-600" aria-label={`${orders.length} orders`}>{orders.length}</span></div><p className="mt-1 text-sm text-slate-600">{description}</p></div></div>
    {orders.length ? <div className="grid gap-3">{orders.map((order) => <OrderCard key={order.id} order={order} />)}</div> : <div className="grid min-h-36 place-items-center rounded-xl border border-dashed border-slate-300 bg-slate-50/40 px-5 py-6 text-center"><div><span className={`mx-auto grid size-10 place-items-center rounded-full ${accent}`}><SectionIcon kind={kind} className="size-5" /></span><p className="mt-3 text-sm font-semibold text-slate-700">{emptyTitle}</p><p className="mt-1 text-xs text-slate-500">{emptyHelp}</p></div></div>}
  </section>
}

export default function StandardOperationsPage() {
  return (
    <ProtectedScreen role="branch_admin" title="Standard Operations">
      <Content />
    </ProtectedScreen>
  )
}

async function Content() {
  const [orders, capacity] = await Promise.all([getStandardOperations(), getStandardCapacity()])
  const current = orders.filter((order) => order.status === 'processing')
  const queue = orders.filter((order) => order.status === 'confirmed').sort((a, b) => (a.position ?? Number.MAX_SAFE_INTEGER) - (b.position ?? Number.MAX_SAFE_INTEGER))
  const ready = orders.filter((order) => order.status === 'ready_for_claiming')
  const available = Math.max(0, capacity.capacity - capacity.inUse)
  const utilization = capacity.capacity > 0 ? Math.min(100, Math.round((capacity.inUse / capacity.capacity) * 100)) : 0
  const progressMaximum = Math.max(1, capacity.capacity)

  return <main className="min-h-screen min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-[90rem]">
    <RememberSummary facts={{ 'In production': current.length, 'Ready for claiming': ready.length }} />
    <header><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Standard Operations</h1><p className="mt-2 max-w-3xl text-slate-600">One operational workspace for B&amp;W Print, Colored Print, Book Binding, and Photo Print.</p><div className="mt-3 flex w-full items-start gap-2 rounded-lg border border-blue-100 bg-blue-50/60 px-3 py-2.5 text-sm leading-5 text-slate-600"><svg aria-hidden="true" viewBox="0 0 24 24" className="mt-0.5 size-4 shrink-0 fill-none stroke-blue-700 stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg><p>Walk-ins are prioritized ahead of Registered orders. Each group remains FIFO; after five consecutive Walk-in starts, one waiting Registered order receives a turn.</p></div></header>

    <section aria-label="Standard operations summary" className="mt-6 overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm">
      <div className="grid lg:grid-cols-[minmax(0,1fr)_17rem]">
        <div className="p-5 sm:p-6">
          <div className="flex items-center gap-3"><span className="grid size-10 shrink-0 place-items-center rounded-lg bg-blue-50 text-blue-700"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><ellipse cx="12" cy="5" rx="8" ry="3"/><path d="M4 5v6c0 1.7 3.6 3 8 3s8-1.3 8-3V5M4 11v6c0 1.7 3.6 3 8 3s8-1.3 8-3v-6"/></svg></span><h2 id="production-capacity-heading" className="text-lg font-extrabold text-[#19285f]">Production Capacity</h2></div>
          <div className="mt-5 flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between"><p className="text-3xl font-extrabold tabular-nums text-[#1f3177]"><span className="sr-only">Used capacity: </span>{capacity.inUse} / {capacity.capacity}<span className="ml-2 text-sm font-semibold text-slate-600">slots in use</span></p><div className="flex gap-5 text-sm sm:text-right"><p><strong className="block font-extrabold tabular-nums text-teal-700">{available}</strong><span className="text-slate-500">available</span></p><p><strong className="block font-extrabold tabular-nums text-[#1f3177]">{utilization}%</strong><span className="text-slate-500">utilized</span></p></div></div>
          <div className="mt-4 h-2.5 overflow-hidden rounded-full bg-slate-100" role="progressbar" aria-label="Standard production capacity utilization" aria-valuemin={0} aria-valuemax={progressMaximum} aria-valuenow={Math.min(capacity.inUse, progressMaximum)} aria-valuetext={`${capacity.inUse} of ${capacity.capacity} production slots in use`}><div className="h-full rounded-full bg-[#315fdc]" style={{ width: `${utilization}%` }} /></div>
          <p className="mt-3 text-xs text-slate-500">{capacity.inUse >= capacity.capacity ? 'All Standard production slots are currently in use.' : 'Capacity available for the next eligible order.'}</p>
        </div>
        <div className="border-t border-slate-200 p-5 sm:p-6 lg:border-l lg:border-t-0">
          <div className="flex items-center gap-3"><span className="grid size-10 shrink-0 place-items-center rounded-lg bg-blue-50 text-blue-700"><SectionIcon kind="queue" /></span><h2 className="text-lg font-extrabold text-[#19285f]">Standard Queue</h2></div>
          <div className="mt-5"><strong className="block text-4xl font-extrabold tabular-nums text-[#1f3177]">{queue.length}</strong><p className="mt-1 text-sm leading-5 text-slate-600">confirmed {queue.length === 1 ? 'order' : 'orders'}<br className="hidden lg:block" /> waiting</p></div>
        </div>
      </div>
    </section>

    <div className="mt-8 grid gap-8">
      <Section title="Current Production" description="Standard orders currently being produced across the shared capacity slots." orders={current} emptyTitle="No orders currently in production." emptyHelp="Processing orders will appear here." kind="production" />
      <Section title="Standard Queue" description="Confirmed orders in their effective processing sequence." orders={queue} emptyTitle="No confirmed Standard orders are waiting." emptyHelp="Orders will appear here in queue order." kind="queue" />
      <Section title="Ready for Claiming" description="Completed production awaiting the separate claim and release workflow." orders={ready} emptyTitle="No orders are ready for claiming." emptyHelp="Completed orders will appear here." kind="ready" />
    </div>
  </div></main>
}
