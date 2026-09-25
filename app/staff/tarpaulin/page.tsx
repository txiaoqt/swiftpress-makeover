import Link from 'next/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { parseTarpaulinQueue } from '../../../lib/order/registered-customer-tarpaulin'
import { readableOrderStatus } from '../../../lib/order/registered-customer-orders'
import { formatStaffDate } from '../../../lib/staff/branch-admin-workspace'

function artworkState(order: NonNullable<ReturnType<typeof parseTarpaulinQueue>>[number]) {
  if (!order.artwork.configuration.layout_design) return 'Print-ready artwork'
  if (order.artwork.approved_at) return 'Artwork approved'
  if (order.artwork.changes_requested_at) return 'Changes requested'
  return order.artwork.version ? 'Awaiting customer review' : 'Awaiting staff revision'
}

export default async function TarpaulinOperationsPage() {
  const { supabase } = await requireBranchAdmin()
  const result = await supabase.rpc('get_branch_tarpaulin_queue')
  const orders = result.error ? null : parseTarpaulinQueue(result.data)
  if (!orders) throw new Error('SwiftPress could not load the Tarpaulin queue.')

  return <main className="min-h-screen min-w-0 bg-slate-50 px-5 py-8 sm:px-8"><div className="mx-auto min-w-0 max-w-6xl">
    <header className="rounded-2xl bg-[#123f5b] p-6 text-white sm:p-8"><div className="flex flex-wrap items-start justify-between gap-4"><div><p className="text-sm font-bold uppercase tracking-[0.18em] text-blue-200">Assigned branch operations</p><h1 className="mt-2 text-3xl font-bold">Tarpaulin Queue</h1><p className="mt-2 text-blue-100">Browse the dedicated production lane and open an order when work is needed.</p></div><Link href="/staff/inventory" className="inline-flex min-h-11 items-center rounded-lg border border-blue-200 px-4 text-sm font-semibold hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white">Inventory</Link></div></header>
    <section className="mt-7 space-y-4"><h2 className="text-2xl font-bold text-[#19285f]">Active orders</h2>
      {!orders.length ? <p className="rounded-xl border border-dashed bg-white p-8 text-center text-slate-600">No active Tarpaulin orders.</p> : orders.map((order) => {
        const config = order.artwork.configuration
        const inventoryReady = order.inventory.every((item) => item.sufficient)
        return <article key={order.id} className="min-w-0 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
          <div className="flex flex-col gap-5 lg:flex-row lg:items-center lg:justify-between"><div className="min-w-0"><div className="flex flex-wrap items-center gap-2"><h3 className="break-all text-xl font-bold text-[#19285f]">{order.order_reference}</h3><span className="rounded-full bg-blue-50 px-2.5 py-1 text-xs font-bold text-blue-800">{readableOrderStatus(order.status)}</span></div><p className="mt-2 break-words text-slate-700">{order.customer_name}{order.position ? ` · Queue #${order.position}` : ''}</p><dl className="mt-4 grid gap-x-8 gap-y-3 text-sm sm:grid-cols-2 lg:grid-cols-4"><div><dt className="text-slate-500">Requested size</dt><dd className="font-bold">{config.requested_width_ft} × {config.requested_height_ft} ft</dd></div><div><dt className="text-slate-500">Material</dt><dd className="break-words font-bold">{config.material_name_snapshot}</dd></div><div><dt className="text-slate-500">Quantity</dt><dd className="font-bold">{config.quantity}</dd></div><div><dt className="text-slate-500">Artwork</dt><dd className="font-bold">{artworkState(order)}</dd></div></dl><p className={`mt-3 text-sm font-semibold ${inventoryReady ? 'text-emerald-700' : 'text-red-700'}`}>{inventoryReady ? 'Inventory ready' : 'Inventory attention required'}</p>{order.estimate.status === 'available' && order.estimate.earliest_ready_at ? <p className="mt-1 text-sm text-slate-500">Production window: {formatStaffDate(order.estimate.earliest_ready_at)} to {formatStaffDate(order.estimate.latest_ready_at ?? order.estimate.earliest_ready_at)}</p> : null}</div><Link href={`/staff/tarpaulin/${order.id}`} prefetch={false} className="inline-flex min-h-11 shrink-0 items-center justify-center self-start rounded-lg border border-blue-500 px-4 font-bold text-blue-700 hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-500">View Tarpaulin Order <span aria-hidden="true" className="ml-2">→</span></Link></div>
        </article>
      })}
    </section>
  </div></main>
}
