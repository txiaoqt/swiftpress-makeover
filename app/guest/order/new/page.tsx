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
    <main className="min-h-screen bg-white px-5 py-14 sm:px-8 sm:py-20 lg:py-24">
      <section className="mx-auto w-full max-w-[42rem]" aria-labelledby="guest-service-heading">
        <h1 id="guest-service-heading" className="text-center text-4xl font-bold tracking-tight text-[#19285f] sm:text-5xl">Choose a Service</h1>
        <p className="mt-4 text-center text-base leading-7 text-slate-700 sm:text-lg">Select a printing service to get started</p>
        <div className="mt-6 text-center">
          <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">Guest order · {branch.name}</p>
          <p className="mt-2 text-sm leading-6 text-slate-600">Your Guest order stays at {branch.address}. The branch for this session is fixed. Tarpaulin is available to registered customers only.</p>
        </div>
        {options.length ? <GuestServiceForm services={options} /> : <p role="status" className="mt-10 rounded-2xl border border-slate-200 bg-slate-50 p-6 text-center font-semibold text-[#19285f]">No Guest services are currently available.</p>}
      </section>
    </main>
  )
}
