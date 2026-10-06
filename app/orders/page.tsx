import Link from 'next/link'

import { CustomerHeader } from '../../components/layout/customer-notification-header'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { parseCustomerOrders } from '../../lib/order/registered-customer-orders'
import { OrdersList } from './orders-list'

export default async function OrdersPage() {
  const { supabase } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc('get_registered_customer_orders')
  const orders = error ? null : parseCustomerOrders(data)

  return (
    <>
      <CustomerHeader variant="dashboard" />
      <main className="min-h-screen bg-white px-5 pb-20 pt-10 sm:px-8 sm:pt-12">
        <div className="mx-auto max-w-6xl">
          <div>
            <div><h1 className="text-4xl font-bold tracking-tight text-[#19285f] sm:text-5xl">Orders</h1><p className="mt-3 text-lg text-slate-700">Manage and track all your print orders.</p></div>
          </div>

          {!orders ? <div className="mt-8"><div className="flex justify-end"><Link href="/order/new" className="inline-flex min-h-12 items-center justify-center rounded-lg bg-[#4774f6] px-5 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">New Order</Link></div><p role="alert" className="mt-5 rounded-lg border border-red-200 bg-red-50 p-4 font-medium text-red-900">Orders could not be loaded.</p></div> : orders.length === 0 ? (
            <OrdersList orders={orders} />
          ) : (
            <OrdersList orders={orders} />
          )}
        </div>
      </main>
    </>
  )
}
