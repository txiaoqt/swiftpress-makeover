import { Suspense } from 'react'
import { BrowserOrderHistory, OrderHistory, OrdersUnavailable } from './order-history'

import { CustomerHeader } from '../../components/layout/customer-notification-header'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { parseCustomerOrders } from '../../lib/order/registered-customer-orders'

async function FreshOrders() {
  const { supabase, customerId } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc('get_registered_customer_orders')
  const orders = error ? null : parseCustomerOrders(data)
  if (!orders) return <OrdersUnavailable />
  return <OrderHistory customerId={customerId} orders={orders} />
}

export default async function OrdersPage() {
  const { customerId } = await requireRegisteredCustomer()

  return (
    <>
      <CustomerHeader variant="dashboard" />
      <main className="min-h-screen bg-white px-5 pb-20 pt-10 sm:px-8 sm:pt-12">
        <div className="mx-auto max-w-6xl">
          <div>
            <div><h1 className="text-4xl font-bold tracking-tight text-[#19285f] sm:text-5xl">Orders</h1><p className="mt-3 text-lg text-slate-700">Manage and track all your print orders.</p></div>
          </div>

          {process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer'
            ? <BrowserOrderHistory key={customerId} customerId={customerId} />
            : <Suspense fallback={<OrderHistory customerId={customerId} />}>
              <FreshOrders />
            </Suspense>}
        </div>
      </main>
    </>
  )
}
