import Link from 'next/link'
import { ServicePricingGuide } from '../../components/dashboard/service-pricing-guide'
import { CustomerHeader } from '../../components/layout/customer-header'
import { requireRegisteredCustomerBranch } from '../../lib/auth/registered-customer-branch'

function getFirstName(metadata: Record<string, unknown> | undefined) {
  const candidates = [metadata?.first_name, metadata?.firstName, metadata?.name, metadata?.full_name]
  for (const candidate of candidates) {
    if (typeof candidate === 'string' && candidate.trim()) return candidate.trim().split(/\s+/)[0]
  }
  return 'Customer'
}

export default async function DashboardPage() {
  const { branch, supabase } = await requireRegisteredCustomerBranch()
  const { data: { user } } = await supabase.auth.getUser()
  const firstName = getFirstName(user?.user_metadata)

  return (
    <>
      <CustomerHeader variant="dashboard" />
      <main className="min-h-screen bg-[#edf1ff] px-5 py-10 sm:px-8 sm:py-14">
        <div className="mx-auto w-full max-w-7xl">
          <section aria-labelledby="customer-dashboard-heading" className="grid gap-6 lg:grid-cols-[1fr_auto] lg:items-end">
            <div>
              <p className="text-sm font-semibold uppercase tracking-[0.14em] text-[#31559d]">Registered Customer</p>
              <h1 id="customer-dashboard-heading" className="mt-2 text-4xl font-bold tracking-tight text-[#1f306f] sm:text-5xl">Hello, {firstName}</h1>
              <p className="mt-3 text-lg text-slate-800">Ready for your next print order?</p>
            </div>
            <div className="flex min-h-11 w-full items-center gap-3 rounded-lg border border-slate-300 bg-white px-4 text-sm text-slate-400 shadow-sm lg:w-64" aria-disabled="true">
              <span>Search</span><span aria-hidden="true" className="ml-auto text-lg text-slate-700">⌕</span>
            </div>
          </section>

          <section aria-label="Order shortcuts" className="mt-9 grid gap-5 md:grid-cols-2">
            <Link href="/order/new" className="group flex min-h-32 items-center gap-5 rounded-2xl bg-white p-6 shadow-md ring-1 ring-slate-200 outline-none transition hover:-translate-y-0.5 hover:shadow-lg focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2">
              <span aria-hidden="true" className="grid h-16 w-16 shrink-0 place-items-center rounded-full bg-[#cbd8ff] text-3xl text-[#345ac3]">☁</span>
              <span><span className="block text-2xl font-bold tracking-tight text-[#1f306f]">Upload New Order</span><span className="mt-1 block text-sm text-slate-500">Submit a new print job</span></span>
            </Link>
            <Link href="/orders" className="group flex min-h-32 items-center gap-5 rounded-2xl bg-white p-6 shadow-md ring-1 ring-slate-200 outline-none transition hover:-translate-y-0.5 hover:shadow-lg focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2">
              <span aria-hidden="true" className="grid h-16 w-16 shrink-0 place-items-center rounded-full bg-[#d9f2ed] text-3xl text-[#08745f]">▰</span>
              <span><span className="block text-2xl font-bold tracking-tight text-[#1f306f]">Orders</span><span className="mt-1 block text-sm text-slate-500">Track your print orders</span></span>
            </Link>
          </section>

          <section aria-labelledby="branch-heading" className="mt-5 rounded-2xl border border-[#bfd5e8] bg-[#e8f5ff] p-5 sm:flex sm:items-center sm:justify-between sm:gap-6">
            <div><h2 id="branch-heading" className="text-sm font-semibold text-[#173d63]">Current ordering branch</h2><p className="mt-1 text-lg font-bold text-slate-950">{branch.name}</p><p className="mt-1 text-sm text-slate-700">{branch.address}</p></div>
            <Link href="/branch-selection" className="mt-4 inline-flex min-h-11 items-center justify-center rounded-lg border border-[#31559d] bg-white px-4 py-2 text-sm font-semibold text-[#1f306f] outline-none transition hover:bg-[#edf1ff] focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2 sm:mt-0">Change Branch</Link>
          </section>

          <div className="mt-5"><ServicePricingGuide /></div>
        </div>
      </main>
    </>
  )
}
