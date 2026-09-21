import Link from 'next/link'
import { SwiftPressWordmark } from '../../components/brand/swiftpress-wordmark'
import { getGuestSession } from '../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../lib/guest/anchored-order-recovery'

export default async function GuestLayout({ children }: { children: React.ReactNode }) {
  const session = await getGuestSession()
  const canChooseService = session?.status === 'open'
  const recovery = session?.status === 'anchored' ? await recoverAnchoredGuestOrder(session) : null

  return <><header className="border-b border-slate-200 bg-white"><div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-4 px-5 py-4 sm:px-8 lg:px-10"><SwiftPressWordmark /><nav aria-label="Guest navigation" className="flex items-center gap-3"><span className="rounded-full bg-blue-50 px-3 py-1 text-sm font-semibold text-[#19285f]">Guest / Walk-In</span>{canChooseService ? <Link href="/guest/order/new" className="rounded-lg px-3 py-2 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-600">Choose service</Link> : recovery ? <Link href={`/guest/order/${recovery.orderId}`} className="rounded-lg px-3 py-2 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-600">Track order</Link> : null}</nav></div></header>{children}</>
}
