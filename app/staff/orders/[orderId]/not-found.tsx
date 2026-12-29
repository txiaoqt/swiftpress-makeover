import Link from '@/web/link'

export default function StaffOrderNotFound() {
  return <main className="grid min-h-[calc(100vh-4rem)] place-items-center px-5"><div className="max-w-md rounded-2xl border border-slate-200 bg-white p-8 text-center shadow-sm"><p className="text-sm font-bold uppercase tracking-wide text-blue-600">Order unavailable</p><h1 className="mt-2 text-2xl font-extrabold text-[#19285f]">This order could not be found.</h1><p className="mt-3 text-slate-600">The reference may be invalid, or the order is not assigned to your branch.</p><Link href="/staff/orders" className="mt-6 inline-flex min-h-11 items-center rounded-lg bg-[#315fdc] px-5 font-bold text-white">Return to Orders</Link></div></main>
}
