import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { isRecord, readableOrderStatus } from '../../../lib/order/registered-customer-orders'
import { markBookBindingReadyAction, releaseBookBindingOrderAction, startBookBindingOrderAction } from './actions'

type QueueOrder = { id: string; order_reference: string; customer_name: string; status: string; quantity: number; total_pages: number; position: number | null; earliest_ready_at: string | null }

function parseQueue(value: unknown): QueueOrder[] {
  if (!Array.isArray(value)) return []
  return value.filter(isRecord).filter((row) => typeof row.id === 'string' && typeof row.order_reference === 'string') as QueueOrder[]
}

export default async function BookBindingOperationsPage() {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_book_binding_queue')
  const orders = error ? [] : parseQueue(data)

  return (
    <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8">
      <div className="mx-auto max-w-6xl">
        <header className="rounded-2xl bg-[#123f5b] p-6 text-white sm:p-8">
          <p className="text-sm font-bold uppercase tracking-[0.18em] text-blue-200">Minimum operational bridge</p>
          <h1 className="mt-2 text-3xl font-bold">Book Binding · Standard Queue</h1>
          <p className="mt-2 max-w-3xl text-blue-100">Only assigned-branch actions required to complete the Registered-Customer Book Binding transaction are available here.</p>
        </header>
        <section className="mt-7 space-y-4" aria-labelledby="queue-heading">
          <h2 id="queue-heading" className="text-2xl font-bold text-[#19285f]">Active orders</h2>
          {orders.length === 0 ? <p className="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-slate-600">No active Book Binding orders.</p> : orders.map((order) => (
            <article key={order.id} className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
              <div className="flex flex-wrap items-start justify-between gap-4">
                <div><div className="flex flex-wrap items-center gap-3"><h3 className="text-xl font-bold text-[#19285f]">{order.order_reference}</h3><span className="rounded-full bg-blue-100 px-3 py-1 text-xs font-bold text-blue-900">{readableOrderStatus(order.status)}</span></div><p className="mt-2 text-slate-600">{order.customer_name} · {order.total_pages} pages · {order.quantity} copies{order.position ? ` · Queue #${order.position}` : ''}</p></div>
                {order.earliest_ready_at ? <p className="text-sm text-slate-500">ETC {new Date(order.earliest_ready_at).toLocaleString('en-PH')}</p> : null}
              </div>
              <div className="mt-5 border-t border-slate-200 pt-5">
                {order.status === 'confirmed' ? (
                  <form action={startBookBindingOrderAction}><input type="hidden" name="order_id" value={order.id} /><button className="min-h-11 rounded-lg bg-[#315fdc] px-5 font-semibold text-white hover:bg-[#243b81]">Start Processing</button></form>
                ) : order.status === 'processing' ? (
                  <form action={markBookBindingReadyAction}><input type="hidden" name="order_id" value={order.id} /><button className="min-h-11 rounded-lg bg-teal-700 px-5 font-semibold text-white hover:bg-teal-800">Mark Ready for Claiming</button></form>
                ) : order.status === 'ready_for_claiming' ? (
                  <form action={releaseBookBindingOrderAction} className="flex flex-col gap-3 sm:flex-row sm:items-end">
                    <input type="hidden" name="order_id" value={order.id} />
                    <label className="flex-1 text-sm font-semibold text-slate-800">Scan claim QR or enter PIN<input name="claim_token" autoComplete="off" required placeholder="QR payload or 6–8 digit PIN" className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-4 font-mono" /></label>
                    <button className="min-h-11 rounded-lg bg-emerald-700 px-5 font-semibold text-white hover:bg-emerald-800">Verify and Release</button>
                  </form>
                ) : null}
              </div>
            </article>
          ))}
        </section>
      </div>
    </main>
  )
}
