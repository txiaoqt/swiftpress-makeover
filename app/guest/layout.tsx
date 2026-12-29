import { LinkProgress } from '@/components/layout/link-progress'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import Image from '@/web/image'
import Link from '@/web/link'
import { getGuestSession } from '../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../lib/guest/anchored-order-recovery'

export default async function GuestLayout({ children }: { children: React.ReactNode }) {
  const branding = getPublicShopBranding()
  const session = await getGuestSession()
  const canChooseService = session?.status === 'open'
  const recovery = session?.status === 'anchored' ? await recoverAnchoredGuestOrder(session) : null
  const { shop_name: shopName } = await branding
  return (
    <div>
      <header className="border-b border-white/10 bg-[#123f5b] text-white">
        <div className="mx-auto flex w-full max-w-7xl flex-col gap-3 px-5 py-3 sm:flex-row sm:items-center sm:justify-between sm:px-8 lg:px-10">
          <Link
            href="/"
            aria-label={`${shopName} home`}
            className="flex w-fit items-center gap-2 rounded-md outline-none focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b]"
          >
            <span className="grid size-10 place-items-center rounded-md bg-white p-0.5">
              <Image
                src="/branding/swiftpress-logo.png"
                alt=""
                width={32}
                height={32}
                priority
              />
            </span>
            <span className="min-w-0 break-words text-xl font-bold tracking-tight text-white">
              {shopName}
            </span>
          <LinkProgress /></Link>

          <nav
            aria-label="Guest navigation"
            className="flex w-full flex-wrap items-center gap-2 sm:w-auto sm:justify-end"
          >
            <span className="inline-flex min-h-10 items-center rounded-md border border-white/20 bg-white/10 px-3 py-2 text-sm font-semibold text-white">
              Guest / Walk-In
            </span>
            {canChooseService ? <Link href="/guest/order/new" className="rounded-lg px-3 py-2 text-sm font-semibold text-white outline-none hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white"><LinkProgress />Choose service</Link> : recovery ? <Link href={`/guest/order/${recovery.orderId}`} className="rounded-lg px-3 py-2 text-sm font-semibold text-white outline-none hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white"><LinkProgress />Track order</Link> : null}
          </nav>
        </div>
      </header>
      {children}
    </div>
  )
}
