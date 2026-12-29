import { LinkProgress } from '@/components/layout/link-progress'
import { Suspense } from 'react'
import Link from 'next/link'
import { Inter } from 'next/font/google'
import { ServicePricingGuide } from '../../components/dashboard/service-pricing-guide'
import { CustomerHeader } from '../../components/layout/customer-notification-header'
import { requireRegisteredCustomerBranch } from '../../lib/auth/registered-customer-branch'

const inter = Inter({
  subsets: ['latin'],
  display: 'swap',
})

function getFirstName(metadata: Record<string, unknown> | undefined) {
  const candidates = [metadata?.first_name, metadata?.firstName, metadata?.name, metadata?.full_name]
  for (const candidate of candidates) {
    if (typeof candidate === 'string' && candidate.trim()) return candidate.trim().split(/\s+/)[0]
  }
  return 'Customer'
}

async function FirstName({ supabase }: { supabase: Awaited<ReturnType<typeof requireRegisteredCustomerBranch>>['supabase'] }) {
  const { data: { user } } = await supabase.auth.getUser()
  return getFirstName(user?.user_metadata)
}

export default async function DashboardPage() {
  const { branch, supabase } = await requireRegisteredCustomerBranch()

  return (
    <div className={inter.className}>
      <CustomerHeader variant="dashboard" />
      <main className="min-h-screen bg-[#edf1ff] px-5 py-8 sm:px-8 sm:py-10">
        <div className="mx-auto w-full max-w-7xl">
          <section aria-labelledby="customer-dashboard-heading">
            <h1 id="customer-dashboard-heading" className="text-3xl font-bold tracking-tight text-[#1f306f] sm:text-4xl">Hello, <Suspense fallback="…"><FirstName supabase={supabase} /></Suspense></h1>
            <p className="mt-2 text-base text-slate-700 sm:text-lg">Ready for your next print order?</p>
          </section>

          <section aria-label="Order shortcuts" className="mt-6 grid gap-4 md:grid-cols-2">
            <Link href="/order/new" className="group flex min-h-28 items-center gap-4 rounded-lg border border-slate-200 bg-white p-5 shadow-sm outline-none transition hover:-translate-y-0.5 hover:border-blue-300 hover:shadow-md focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2">
              <span aria-hidden="true" className="grid size-12 shrink-0 place-items-center rounded-lg bg-[#dbe5ff] text-[#345ac3]"><svg viewBox="0 0 24 24" className="size-6" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="M12 16V4m0 0L7.5 8.5M12 4l4.5 4.5"/><path d="M5 13v5a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-5"/></svg></span>
              <span><span className="block text-xl font-bold tracking-tight text-[#1f306f] sm:text-2xl">Start a New Order</span><span className="mt-1 block text-sm text-slate-500">Choose a service and upload your files</span></span>
            <LinkProgress /></Link>
            <Link href="/orders" className="group flex min-h-28 items-center gap-4 rounded-lg border border-slate-200 bg-white p-5 shadow-sm outline-none transition hover:-translate-y-0.5 hover:border-blue-300 hover:shadow-md focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2">
              <span aria-hidden="true" className="grid size-12 shrink-0 place-items-center rounded-lg bg-[#e3f4ef] text-[#08745f]"><svg viewBox="0 0 24 24" className="size-6" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="M5 6h16l-2 8H7L5 3H2"/><circle cx="9" cy="19" r="1.5"/><circle cx="18" cy="19" r="1.5"/></svg></span>
              <span><span className="block text-xl font-bold tracking-tight text-[#1f306f] sm:text-2xl">Orders</span><span className="mt-1 block text-sm text-slate-500">Track your print orders</span></span>
            <LinkProgress /></Link>
          </section>

          <section aria-labelledby="branch-heading" className="mt-4 rounded-lg border border-[#bfd5e8] bg-[#e8f5ff] p-4 sm:flex sm:items-center sm:justify-between sm:gap-6">
            <div><h2 id="branch-heading" className="text-sm font-semibold text-[#173d63]">Current Branch</h2><p className="mt-1 text-lg font-bold text-slate-950">{branch.name}</p><p className="mt-1 text-sm text-slate-700">{branch.address}</p></div>
            <Link href="/branch-selection" className="mt-4 inline-flex min-h-11 items-center justify-center rounded-lg border border-[#31559d] bg-white px-4 py-2 text-sm font-semibold text-[#1f306f] outline-none transition hover:bg-[#edf1ff] focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2 sm:mt-0">Change Branch<LinkProgress /></Link>
          </section>

          <div className="mt-6"><ServicePricingGuide /></div>
        </div>
      </main>
    </div>
  )
}
