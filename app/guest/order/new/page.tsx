import { redirect } from 'next/navigation'

import { getGuestSession } from '../../../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../../../lib/guest/anchored-order-recovery'
import { createClient } from '../../../../lib/supabase/server'
import { GuestServiceForm } from './guest-service-form'

export default async function GuestServiceSelectionPage() {
  const session = await getGuestSession()
  if (!session) redirect('/guest/session-ended')
  if (session.status === 'anchored') {
    const recovery = await recoverAnchoredGuestOrder(session)
    if (recovery) redirect(`/guest/order/${recovery.orderId}`)
    redirect('/guest/session-ended')
  }

  const supabase = await createClient()
  const [
    { data: branch, error: branchError },
    { data: services, error: serviceError },
  ] = await Promise.all([
    supabase.from('public_active_branches').select('id, name, address').eq('id', session.branchId).maybeSingle(),
    supabase.from('public_service_catalog').select('code, display_name, sort_order').eq('allows_walk_in_orders', true).order('sort_order'),
  ])

  if (branchError) {
    throw new Error('SwiftPress could not load the Guest branch.')
  }
  if (serviceError) {
    throw new Error('SwiftPress could not load Guest services.')
  }
  if (!branch) redirect('/guest/session-ended')
  const options = (services ?? [])
    .filter((service) => ['bw_print', 'colored_print', 'book_binding', 'photo_print'].includes(service.code))
    .map((service) => ({ code: service.code, displayName: service.display_name }))

  return (
    <main className="bg-slate-50 px-5 pb-8 pt-10 sm:px-8 sm:pb-10 sm:pt-16 lg:pt-20">
      <section className="mx-auto w-full max-w-3xl" aria-labelledby="guest-service-heading">
        <h1 id="guest-service-heading" className="text-center text-3xl font-bold tracking-tight text-[#1f306f] sm:text-4xl">Choose a Service</h1>
        <p className="mt-2 text-center text-base leading-7 text-slate-700 sm:text-lg">Select a printing service to get started</p>
        <div className="mt-6 rounded-lg border border-teal-200 bg-teal-50 p-4 text-center"><p className="text-sm font-semibold text-teal-900">Guest order at {branch.name}</p><p className="mt-1 text-sm leading-6 text-teal-950">{branch.address}. Your Walk-in session and order stay fixed to this branch.</p></div>
        {options.length ? <GuestServiceForm services={options} /> : <p role="status" className="mt-6 rounded-lg border border-slate-200 bg-white p-6 text-center font-semibold text-[#19285f] shadow-sm">No Guest services are currently available.</p>}
        <div className="mt-6 flex items-center gap-3 rounded-lg border border-blue-100 bg-blue-50/70 px-4 py-2.5 text-left">
          <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" className="size-5 shrink-0 text-teal-700" stroke="currentColor" strokeWidth="1.8">
            <circle cx="12" cy="12" r="9" />
            <path d="M12 10.5v5M12 7.5h.01" strokeLinecap="round" />
          </svg>
          <p className="min-w-0 break-words text-sm leading-5 text-slate-600">Tarpaulin printing requires a registered account.</p>
        </div>
      </section>
    </main>
  )
}
