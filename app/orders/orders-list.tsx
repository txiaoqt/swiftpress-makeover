'use client'

import { LinkProgress } from '@/components/layout/link-progress'
import { formatOrderDate } from '../../lib/presentation/order-date'
import { BulkOrderBadge } from '../../components/order/bulk-order-badge'

import Link from '@/web/link'
import { useMemo, useState } from 'react'

import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
import { readableOrderStatus, type CustomerOrderSummary } from '../../lib/order/registered-customer-orders'

type StatusFilter = 'all' | 'confirmed' | 'processing' | 'ready_for_claiming' | 'completed'

const statusTabs: Array<{ label: string; value: StatusFilter }> = [
  { label: 'All', value: 'all' },
  { label: 'In-Queue', value: 'confirmed' },
  { label: 'Processing', value: 'processing' },
  { label: 'Ready for Pickup', value: 'ready_for_claiming' },
  { label: 'Completed', value: 'completed' },
]

export function OrdersList({ orders }: { orders: CustomerOrderSummary[] }) {
  const [statusFilter, setStatusFilter] = useState<StatusFilter>('all')
  const [searchQuery, setSearchQuery] = useState('')

  const visibleOrders = useMemo(() => {
    const normalizedQuery = searchQuery.trim().toLocaleLowerCase('en-PH')
    return orders.filter((order) => {
      const matchesStatus = statusFilter === 'all' || !order.closed_at && order.status === statusFilter
      const matchesSearch = normalizedQuery === '' || [
        order.order_reference,
        order.service_display_name,
        order.branch_name,
      ].some((value) => value.toLocaleLowerCase('en-PH').includes(normalizedQuery))
      return matchesStatus && matchesSearch
    })
  }, [orders, searchQuery, statusFilter])

  return (
    <>
      <div className="customer-order-tools mt-8 flex flex-col gap-4 border-b border-slate-200 pb-5 lg:flex-row lg:items-end lg:justify-between">
        <select id="mobile-order-status" aria-label="Order status" value={statusFilter}
          onChange={event => setStatusFilter(event.target.value as StatusFilter)}
          className="min-w-0 rounded-lg border border-slate-300 bg-slate-50 px-2 text-slate-800 sm:hidden">
          {statusTabs.map(tab => <option key={tab.value} value={tab.value}>{tab.value === 'all' ? 'All statuses' : tab.label}</option>)}
        </select>
        <div aria-label="Filter orders by status" className="flex flex-wrap gap-2">
          {statusTabs.map((tab) => {
            const isSelected = statusFilter === tab.value
            return (
              <button
                key={tab.value}
                type="button"
                aria-pressed={isSelected}
                onClick={() => setStatusFilter(tab.value)}
                className={`min-h-10 rounded-lg border px-3 py-2 text-sm font-semibold outline-none transition focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 ${isSelected ? 'border-[#315fdc] bg-[#315fdc] text-white' : 'border-slate-300 bg-white text-slate-700 hover:border-[#4774f6] hover:bg-[#f7f8ff] hover:text-[#243b81]'}`}
              >
                {tab.label}
              </button>
            )
          })}
        </div>

        <div className="flex flex-col gap-3 sm:flex-row sm:items-center">
          <label htmlFor="orders-search" className="sr-only">Search orders</label>
          <input
            id="orders-search"
            type="search"
            value={searchQuery}
            onChange={(event) => setSearchQuery(event.target.value)}
            placeholder="Search orders"
            className="min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4 text-sm text-slate-950 outline-none placeholder:text-slate-500 focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 sm:w-64"
          />
          <Link href="/order/new" className="inline-flex min-h-12 shrink-0 items-center justify-center gap-2 rounded-lg border border-[#c7d4ff] bg-[#edf0ff] px-4 text-sm font-semibold text-[#243b81] outline-none transition hover:border-[#aebdf2] hover:bg-[#dfe6ff] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">
            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className="size-4.5 shrink-0">
              <path d="M12 16V4m0 0L7.5 8.5M12 4l4.5 4.5" />
              <path d="M5 14.5v3A2.5 2.5 0 0 0 7.5 20h9a2.5 2.5 0 0 0 2.5-2.5v-3" />
            </svg>
            New Order
          <LinkProgress /></Link>
        </div>
      </div>

      {orders.length === 0 ? (
        <div className="mt-8 rounded-lg border border-dashed border-slate-300 px-5 py-12 text-center sm:py-14"><h2 className="text-xl font-bold text-[#19285f]">No orders yet</h2><p className="mt-2 text-slate-600">Your confirmed orders will appear here.</p></div>
      ) : visibleOrders.length === 0 ? (
        <div className="mt-8 rounded-lg border border-slate-200 px-5 py-10 text-center"><h2 className="text-xl font-bold text-[#19285f]">No matching orders</h2><p className="mt-2 text-slate-600">Try changing your search or status filter.</p></div>
      ) : (
        <div className="customer-order-results mt-8 overflow-hidden rounded-lg border border-slate-200">
          {visibleOrders.map((order) => (
            <Link key={order.id} href={`/orders/${order.id}`} className="group grid gap-4 border-b border-slate-200 p-5 outline-none transition last:border-0 hover:bg-[#f7f8ff] focus-visible:bg-[#f7f8ff] focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[#315fdc] sm:p-6 md:grid-cols-[minmax(0,1fr)_auto_auto_auto] md:items-center md:gap-6">
              <div className="min-w-0"><p className="truncate text-lg font-bold text-slate-950">{order.order_reference}</p><BulkOrderBadge eligible={order.bulk_eligible??false}/><p className="mt-1 text-sm text-slate-600">{order.service_display_name} <span aria-hidden="true">·</span> {formatOrderDate(order.created_at)}</p><p className="mt-2 text-sm font-medium text-slate-700">Branch: {order.branch_name}</p></div>
              <div className="flex flex-wrap items-center justify-between gap-3 md:contents">
                <p className="font-bold text-[#19285f] md:text-right">{formatPhp(Number(order.total_amount))}</p>
                <span className={`w-fit rounded-full px-3 py-1 text-xs font-bold ${order.closed_at ? 'bg-red-100 text-red-950' : order.status === 'pending' ? 'bg-amber-100 text-amber-950' : order.status === 'confirmed' || order.status === 'processing' ? 'bg-blue-100 text-blue-950' : order.status === 'ready_for_claiming' ? 'bg-emerald-100 text-emerald-950' : order.status === 'completed' ? 'bg-slate-200 text-slate-800' : ['cancelled', 'rejected', 'failed'].includes(order.status) ? 'bg-red-100 text-red-950' : 'bg-slate-200 text-slate-800'}`}>{order.closed_at ? 'Cancelled — Not Fulfilled' : readableOrderStatus(order.status)}</span>
                <span aria-hidden="true" className="hidden text-xl text-slate-400 transition group-hover:translate-x-0.5 group-hover:text-[#315fdc] md:block">→</span>
              </div>
            <LinkProgress /></Link>
          ))}
        </div>
      )}
    </>
  )
}
