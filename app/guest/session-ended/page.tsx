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
  return <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10"><section className="mx-auto max-w-xl text-center rounded-2xl border border-slate-200 bg-white p-8 shadow-sm"><h1 className="text-2xl font-bold text-[#19285f]">Guest session unavailable</h1><p className="mt-4 leading-7 text-slate-600">Your secure Guest session has ended because the order was completed, the session expired, or its credentials can no longer be verified. Scan the branch QR code again to begin a new session.</p><Link href="/" className="mt-7 inline-flex min-h-12 items-center rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Return home</Link></section></main>
}
