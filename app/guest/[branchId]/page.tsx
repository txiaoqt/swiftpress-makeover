import { notFound, redirect } from 'next/navigation'

import { getGuestSession } from '../../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../../lib/guest/anchored-order-recovery'
import { createClient } from '../../../lib/supabase/server'
import { StartGuestForm } from './start-guest-form'

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export default async function GuestBranchEntryPage({ params }: { params: Promise<{ branchId: string }> }) {
  const { branchId } = await params
  if (!uuidPattern.test(branchId)) notFound()

  const supabase = await createClient()
  const { data: branch, error: branchError } = await supabase
    .from('public_active_branches')
    .select('id, name, address')
    .eq('id', branchId)
    .maybeSingle()

  if (branchError) {
    throw new Error('SwiftPress could not load the Guest branch.')
  }
  if (!branch) notFound()

  const session = await getGuestSession()
  if (session?.branchId === branchId) {
    if (session.status === 'open') redirect('/guest/order/new')
    const recovery = await recoverAnchoredGuestOrder(session)
    if (recovery) redirect(`/guest/order/${recovery.orderId}`)
    redirect('/guest/session-ended')
  }

  return (
    <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
      <section className="mx-auto w-full max-w-xl rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8" aria-labelledby="guest-entry-heading">
        <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">SwiftPress Guest</p>
        <h1 id="guest-entry-heading" className="mt-4 text-3xl font-bold tracking-tight text-slate-950">Order at {branch.name}</h1>
        <p className="mt-3 text-sm leading-6 text-slate-600">{branch.address}</p>
        <div className="mt-6 rounded-xl border border-teal-200 bg-teal-50 p-4 text-sm leading-6 text-teal-950">
          Your secure Guest session lasts 30 minutes while you prepare and submit your order. It stays fixed to this branch.
        </div>
        {session ? <p role="alert" className="mt-6 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm leading-6 text-amber-950">Your current Guest session belongs to another branch. Finish or let that session expire before scanning a different branch QR code.</p> : <StartGuestForm branchId={branchId} />}
      </section>
    </main>
  )
}
