import Link from 'next/link'

import { CustomerHeader } from '../../components/layout/customer-header'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
import { parseCustomerOrders, readableOrderStatus } from '../../lib/order/registered-customer-orders'

export default async function OrdersPage() {
  const { supabase } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc('get_registered_customer_orders')
  const orders = error ? null : parseCustomerOrders(data)

  return (
    <>
      <CustomerHeader variant="dashboard" />
      <main className="min-h-screen bg-white px-5 py-10 sm:px-8">
        <div className="mx-auto max-w-6xl">
          <div className="flex flex-wrap items-end justify-between gap-5">
            <div><h1 className="text-4xl font-bold text-[#19285f] sm:text-5xl">Orders</h1><p className="mt-3 text-lg text-slate-700">Manage and track all your print orders.</p></div>
            <Link href="/order/new" className="inline-flex min-h-12 items-center rounded-xl bg-[#edf0ff] px-5 font-bold text-[#243b81] ring-1 ring-[#c7d4ff] hover:bg-[#dfe6ff]">New Order</Link>
          </div>

          {!orders ? <p className="mt-8 rounded-xl border border-red-200 bg-red-50 p-4 text-red-900">Orders could not be loaded.</p> : orders.length === 0 ? (
            <div className="mt-8 rounded-2xl border border-dashed border-slate-300 p-10 text-center"><h2 className="text-xl font-bold">No orders yet</h2><p className="mt-2 text-slate-600">Your confirmed orders will appear here.</p></div>
          ) : (
            <div className="mt-8 overflow-hidden rounded-2xl border border-slate-200 shadow-md">
              {orders.map((order) => (
                <Link key={order.id} href={`/orders/${order.id}`} className="grid gap-3 border-b border-slate-200 p-5 transition last:border-0 hover:bg-slate-50 sm:grid-cols-[1fr_auto_auto] sm:items-center">
                  <div><p className="text-lg font-bold text-slate-950">{order.order_reference}</p><p className="mt-1 text-sm text-slate-500">{order.service_display_name} · {new Date(order.created_at).toLocaleString('en-PH')}</p><p className="mt-1 text-sm font-semibold text-slate-700">Branch: {order.branch_name}</p></div>
                  <p className="font-bold text-[#19285f]">{formatPhp(Number(order.total_amount))}</p>
                  <span className={`w-fit rounded-full px-3 py-1 text-xs font-bold ${order.status === 'ready_for_claiming' ? 'bg-emerald-100 text-emerald-900' : order.status === 'completed' ? 'bg-slate-200 text-slate-800' : 'bg-blue-100 text-blue-900'}`}>{readableOrderStatus(order.status)}</span>
                </Link>
              ))}
            </div>
          )}
        </div>
      </main>
    </>
  )
}
