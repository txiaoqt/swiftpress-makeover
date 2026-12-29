'use client'

import { usePathname } from 'next/navigation'

const titles: Record<string, string> = {
  '/dashboard': 'Dashboard',
  '/orders': 'Orders',
  '/order/new': 'New Order',
  '/branch-selection': 'Choose a branch',
  '/notifications': 'Notifications',
  '/account': 'Account',
  '/super-admin': 'Dashboard',
  '/super-admin/branches': 'Branch Management',
  '/super-admin/staff': 'Staff Management',
  '/super-admin/configuration': 'Global Configuration',
  '/super-admin/inventory': 'Inventory Administration',
  '/super-admin/reports': 'Reporting & Export',
  '/staff': 'Dashboard',
  '/staff/orders': 'Orders',
  '/staff/job-batches': 'Job Batches',
  '/staff/order-verification': 'Order Verification',
  '/staff/standard-operations': 'Standard Operations',
  '/staff/tarpaulin': 'Tarpaulin Operations',
  '/staff/release-records': 'Order Release Log',
  '/staff/reports': 'Reports',
  '/staff/inventory': 'Inventory',
  '/staff/inventory-transactions': 'Inventory Transactions',
}

export default function AdminLoading() {
  const path = usePathname()
  const title = titles[path] ?? (path.startsWith('/orders/') ? 'Order details' : undefined)
  return (
    <main data-admin-loading="" aria-busy="true" className="mx-auto max-w-[90rem] space-y-6 px-4 py-7 sm:px-6 lg:px-8">
      <div role="status">
        <h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">
          {title ?? 'Loading…'}
        </h1>
        {title && <span className="sr-only">Loading…</span>}
      </div>
      <div aria-hidden="true" className="space-y-6 motion-safe:animate-pulse">
        <div className="h-4 w-2/3 max-w-lg rounded bg-slate-200" />
        <div className="rounded-xl border border-slate-200 bg-white px-5 shadow-sm">
          {[1, 2, 3, 4].map(row => (
            <div key={row} className="flex h-16 items-center gap-6 border-b border-slate-100 last:border-0">
              <div className="h-3 w-1/3 rounded bg-slate-200" />
              <div className="h-3 w-1/4 rounded bg-slate-100" />
              <div className="ml-auto h-5 w-16 rounded-full bg-slate-100" />
            </div>
          ))}
        </div>
      </div>
    </main>
  )
}
