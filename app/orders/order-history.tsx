'use client'

import { QueryClientContext, useQuery, useQueryClient } from '@tanstack/react-query'
import { useContext, useEffect, useState } from 'react'
import Link from '@/web/link'
import { createClient } from '@/lib/supabase/client'
import { parseCustomerOrders, type CustomerOrderSummary } from '@/lib/order/registered-customer-orders'
import { OrdersList } from './orders-list'

const historyKey = (customerId: string) => ['customer', customerId, 'orders'] as const
const previewWindowMs = 30_000

export function OrderHistory({ customerId, orders }: {
  customerId: string
  orders?: CustomerOrderSummary[]
}) {
  const client = useContext(QueryClientContext)
  const [previous] = useState(() => {
    const query = client?.getQueryCache().find<CustomerOrderSummary[]>({
      queryKey: historyKey(customerId),
    })
    return query && !query.isStaleByTime(previewWindowMs) ? query.state.data : undefined
  })
  useEffect(() => {
    if (orders) client?.setQueryData(historyKey(customerId), orders)
  }, [client, customerId, orders])

  if (orders) return <OrdersList orders={orders} />
  return <LoadingHistory previous={previous} />
}

function LoadingHistory({ previous }: { previous?: CustomerOrderSummary[] }) {
  return (
    <div aria-busy="true">
      <HistoryStatus showingPrevious={!!previous} />
      {previous && <div inert><OrdersList orders={previous} /></div>}
    </div>
  )
}

function HistoryStatus({ showingPrevious }: { showingPrevious: boolean }) {
  return <p role="status" className="mt-5 text-sm text-slate-600">
    {showingPrevious ? 'Showing your last order list while we check for updates…' : 'Loading orders…'}
  </p>
}

export function OrdersUnavailable({ retry }: { retry?: () => void }) {
  return <div className="mt-8">
    <div className="flex justify-end">
      <Link href="/order/new" className="inline-flex min-h-12 items-center justify-center rounded-lg bg-[#4774f6] px-5 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">New Order</Link>
    </div>
    <p role="alert" className="mt-5 rounded-lg border border-red-200 bg-red-50 p-4 font-medium text-red-900">
      Orders could not be loaded. {retry && <button className="underline" onClick={retry}>Retry</button>}
    </p>
  </div>
}

export function BrowserOrderHistory({ customerId }: { customerId: string }) {
  const client = useQueryClient()
  const queryKey = historyKey(customerId)
  const query = useQuery({
    queryKey,
    staleTime: 0,
    gcTime: previewWindowMs,
    queryFn: async ({ signal }) => {
      // The page checks current role and recovery state before mounting this
      // query. Bind the RPC to the same customer if another tab signs in.
      const supabase = createClient()
      const { data: { session }, error: sessionError } = await supabase.auth.getSession()
      if (sessionError || session?.user.id !== customerId) throw Error('Customer session changed')
      signal.throwIfAborted()
      const { data, error } = await supabase.rpc('get_registered_customer_orders')
        .setHeader('Authorization', `Bearer ${session.access_token}`)
        .abortSignal(signal)
      signal.throwIfAborted()
      const orders = error ? null : parseCustomerOrders(data)
      if (!orders) throw Error('Orders could not be loaded')
      return orders
    },
  })
  if (query.isError) return <OrdersUnavailable retry={() => { void query.refetch() }} />
  if (!query.data) return <LoadingHistory />
  const cached = client.getQueryCache().find({ queryKey, exact: true })
  const showingPrevious = query.isFetching && !!cached && !cached.isStaleByTime(previewWindowMs)
  return <div aria-busy={query.isFetching || undefined}>
    {query.isFetching && <HistoryStatus showingPrevious={showingPrevious} />}
    <div inert={query.isFetching || undefined} hidden={query.isFetching && !showingPrevious}>
      <OrdersList orders={query.data} />
    </div>
  </div>
}
