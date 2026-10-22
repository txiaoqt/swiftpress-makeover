import Link from 'next/link'
import { redirect } from 'next/navigation'
import { getGuestSession } from '../../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../../lib/guest/anchored-order-recovery'

export default async function GuestSessionEndedPage() {
  const session = await getGuestSession()
  if (session?.status === 'open') redirect('/guest/order/new')
  if (session?.status === 'anchored') {
    const recovery = await recoverAnchoredGuestOrder(session)
    if (recovery) redirect(`/guest/order/${recovery.orderId}`)
  }
  return (
    <main className="min-h-screen bg-slate-50 px-5 pb-20 pt-10 sm:px-8 sm:pt-12">
      <section className="mx-auto max-w-2xl" aria-labelledby="guest-session-ended-heading">
        <div className="rounded-xl border border-slate-200 bg-white px-6 py-7 text-center shadow-sm sm:px-10 sm:py-8">
          <div className="mx-auto grid size-14 place-items-center rounded-full bg-red-50 text-red-500">
            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" className="size-7" stroke="currentColor" strokeWidth="1.8">
              <circle cx="12" cy="12" r="8.5" />
              <path d="M12 7.5v5l3.25 2" strokeLinecap="round" strokeLinejoin="round" />
            </svg>
          </div>

          <h1 id="guest-session-ended-heading" className="mt-4 text-3xl font-bold tracking-tight text-[#1f306f]">
            Walk-in session unavailable
          </h1>
          <p className="mx-auto mt-3 max-w-md text-base leading-7 text-slate-600">
            Your Walk-in session is no longer available, so this order cannot be continued.
          </p>
          <Link
            href="/"
            className="mt-6 inline-flex min-h-12 items-center justify-center rounded-lg bg-[#4774f6] px-6 py-3 font-semibold text-white outline-none transition-colors hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 focus-visible:ring-offset-white"
          >
            Return to home
          </Link>
        </div>

        <div className="mt-6 flex items-start gap-3 rounded-lg border border-blue-100 bg-blue-50/70 px-4 py-4 sm:px-5">
          <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" className="mt-0.5 size-5 shrink-0 text-blue-600" stroke="currentColor" strokeWidth="1.8">
            <circle cx="12" cy="12" r="9" />
            <path d="M12 10.5v5M12 7.5h.01" strokeLinecap="round" />
          </svg>
          <div className="min-w-0">
            <h2 className="text-sm font-semibold text-slate-700">
              Need to place another order?
            </h2>
            <p className="mt-1 text-sm leading-6 text-slate-600">
              Scan the QR code again to start a new Walk-in session.
            </p>
          </div>
        </div>
      </section>
    </main>
  )
}
