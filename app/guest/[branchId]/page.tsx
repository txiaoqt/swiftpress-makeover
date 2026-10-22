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
    <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8 sm:py-10">
      <section className="mx-auto w-full max-w-xl rounded-lg border border-slate-200 bg-white p-6 shadow-sm sm:p-8" aria-labelledby="guest-entry-heading">
        <div className="text-center">
          <div className="mx-auto grid size-12 place-items-center rounded-full bg-blue-100 text-blue-700">
            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" className="size-6" stroke="currentColor" strokeWidth="1.8">
              <path d="M7 8V4h10v4M7 17H5.5A2.5 2.5 0 0 1 3 14.5v-4A2.5 2.5 0 0 1 5.5 8h13a2.5 2.5 0 0 1 2.5 2.5v4a2.5 2.5 0 0 1-2.5 2.5H17" strokeLinecap="round" strokeLinejoin="round" />
              <path d="M7 14h10v6H7z" strokeLinejoin="round" />
              <path d="M17.5 11h.01" strokeLinecap="round" />
            </svg>
          </div>
          <h1 id="guest-entry-heading" className="mt-4 text-3xl font-bold tracking-tight text-[#1f306f]">
            Start a Guest Order
          </h1>
          <p className="mt-2 text-base text-slate-600">No account needed.</p>
        </div>

        <div className="mt-6 border-t border-slate-200 pt-6">
          <div className="flex items-start gap-3">
            <div className="grid size-10 shrink-0 place-items-center rounded-lg bg-slate-100 text-[#1f306f]">
              <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" className="size-5" stroke="currentColor" strokeWidth="1.8">
                <path d="M12 21s6-5.2 6-11a6 6 0 1 0-12 0c0 5.8 6 11 6 11Z" strokeLinejoin="round" />
                <circle cx="12" cy="10" r="2" />
              </svg>
            </div>
            <div className="min-w-0">
              <h2 className="break-words text-lg font-bold leading-6 text-[#1f306f]">{branch.name}</h2>
              <p className="mt-1 break-words text-sm leading-6 text-slate-600">{branch.address}</p>
            </div>
          </div>
        </div>

        <div className="mt-5 flex items-start gap-3 rounded-lg border border-blue-100 bg-blue-50/70 p-4">
          <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" className="mt-0.5 size-5 shrink-0 text-blue-600" stroke="currentColor" strokeWidth="1.8">
            <circle cx="12" cy="12" r="9" />
            <path d="M12 10.5v5M12 7.5h.01" strokeLinecap="round" />
          </svg>
          <div className="min-w-0">
            <h2 className="text-sm font-semibold text-slate-700">Walk-in session</h2>
            <p className="mt-1 text-sm leading-6 text-slate-600">Your Walk-in session is valid for 30 minutes and stays connected to this location.</p>
          </div>
        </div>
        {session ? <p role="alert" className="mt-6 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm leading-6 text-amber-950">Your current Walk-in session belongs to another branch. Finish or let that session expire before scanning a different branch QR code.</p> : <StartGuestForm branchId={branchId} />}
      </section>
    </main>
  )
}
