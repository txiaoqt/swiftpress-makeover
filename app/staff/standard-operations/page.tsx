import Link from 'next/link'

import { StandardOrderAction } from '../../../components/staff/standard-order-action'
import { formatStaffDate } from '../../../lib/staff/branch-admin-workspace'
import { getStandardCapacity, getStandardOperations, type StandardOperationOrder } from '../../../lib/staff/standard-operations'
import { markStandardOrderReadyAction, startStandardOrderAction } from './actions'

function WorkSummary({ order }: { order: StandardOperationOrder }) {
  if ((order.serviceCode === 'bw_print' || order.serviceCode === 'colored_print') && order.printablePages !== null) {
    return <>{order.printablePages * order.quantity} printed pages{order.blankPages ? ` · ${order.blankPages * order.quantity} blank pages excluded` : ''}</>
  }
  if (order.serviceCode === 'photo_print') return <>{order.quantity} {order.quantity === 1 ? 'piece' : 'pieces'}</>
  return <>{order.totalPages ? `${order.totalPages * order.quantity} pages` : `${order.quantity} copies`}</>
}

function OrderCard({ order }: { order: StandardOperationOrder }) {
  return <article className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
    <div className="flex flex-wrap items-start justify-between gap-4">
      <div>
        <div className="flex flex-wrap items-center gap-2"><h3 className="font-bold text-[#19285f]">{order.orderReference}</h3><span className="rounded-full bg-blue-50 px-2.5 py-1 text-xs font-bold text-blue-800">{order.serviceDisplayName}</span><span className="rounded-full bg-teal-50 px-2.5 py-1 text-xs font-semibold text-teal-700">{order.orderType === 'walk_in' ? 'Walk-in' : 'Registered'}</span></div>
        <p className="mt-2 text-sm text-slate-700">{order.customerDisplayName}</p>
        <p className="mt-1 text-xs text-slate-500"><WorkSummary order={order} />{order.paperSize ? ` · ${order.paperSize.toUpperCase()}` : ''}{order.paperStockDisplayName ? ` · ${order.paperStockDisplayName}` : ''}{order.position ? ` · Queue #${order.position}` : ''}</p>
        {order.earliestReadyAt ? <p className="mt-1 text-xs text-slate-500">Estimated completion: {formatStaffDate(order.earliestReadyAt)}</p> : null}
      </div>
      <Link href={`/staff/orders/${order.id}`} prefetch={false} className="inline-flex min-h-10 items-center rounded-lg border border-blue-500 px-3 text-sm font-bold text-blue-600 hover:bg-blue-50">View order <span aria-hidden="true" className="ml-2">→</span></Link>
    </div>
    {order.status !== 'ready_for_claiming' ? <div className="mt-4 border-t border-slate-100 pt-4">{order.status === 'confirmed'
      ? <StandardOrderAction action={startStandardOrderAction} orderId={order.id} serviceCode={order.serviceCode} label="Start Processing" />
      : <StandardOrderAction action={markStandardOrderReadyAction} orderId={order.id} serviceCode={order.serviceCode} label="Mark Ready for Claiming" tone="teal" />}</div> : null}
  </article>
}

function Section({ title, description, orders, empty }: { title: string; description: string; orders: StandardOperationOrder[]; empty: string }) {
  return <section aria-labelledby={`${title.toLowerCase().replaceAll(' ', '-')}-heading`}>
    <div className="mb-4"><h2 id={`${title.toLowerCase().replaceAll(' ', '-')}-heading`} className="text-xl font-bold text-[#19285f]">{title}</h2><p className="mt-1 text-sm text-slate-600">{description}</p></div>
    {orders.length ? <div className="grid gap-4">{orders.map((order) => <OrderCard key={order.id} order={order} />)}</div> : <p className="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-sm text-slate-600">{empty}</p>}
  </section>
}

export default async function StandardOperationsPage() {
  const orders = await getStandardOperations()
  const capacity = await getStandardCapacity()
  const current = orders.filter((order) => order.status === 'processing')
  const queue = orders.filter((order) => order.status === 'confirmed').sort((a, b) => (a.position ?? Number.MAX_SAFE_INTEGER) - (b.position ?? Number.MAX_SAFE_INTEGER))
  const ready = orders.filter((order) => order.status === 'ready_for_claiming')
  return <main className="min-h-screen px-5 py-8 sm:px-8"><div className="mx-auto max-w-6xl">
    <header><p className="text-sm font-bold uppercase tracking-[0.18em] text-teal-700">Assigned branch operations</p><h1 className="mt-2 text-3xl font-bold text-[#19285f]">Standard Operations</h1><p className="mt-2 max-w-3xl text-slate-600">One operational workspace for B&amp;W Print, Colored Print, Book Binding, and Photo Print.</p></header>
    <p className="mt-4 max-w-3xl text-xs text-slate-500">Orders are processed in queue order. Walk-in orders are prioritized, while registered orders are still given a fair turn.</p>
    <div className="mt-6 rounded-xl border border-blue-200 bg-blue-50 px-4 py-3 text-sm text-blue-950">
      <p className="font-bold">{capacity.inUse} of {capacity.capacity} production slots in use</p>
      {capacity.inUse >= capacity.capacity ? <p className="mt-1">All Standard production slots are currently in use.</p> : <p className="mt-1">{capacity.capacity - capacity.inUse} {capacity.capacity - capacity.inUse === 1 ? 'slot is' : 'slots are'} available for the next eligible orders.</p>}
    </div>
    <div className="mt-8 grid gap-10">
      <Section title="Current Production" description="Standard orders currently being produced across the shared capacity slots." orders={current} empty="No Standard order is currently Processing." />
      <Section title="Standard Queue" description="Confirmed orders shown in their persisted shared-lane positions." orders={queue} empty="No Confirmed Standard orders are waiting." />
      <Section title="Ready for Claiming" description="Completed production awaiting the separate claim and release workflow." orders={ready} empty="No Standard orders are Ready for Claiming." />
    </div>
  </div></main>
}
