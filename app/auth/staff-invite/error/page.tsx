import type { Metadata } from '@/web/metadata'
import Link from '@/web/link'
import { getPublicShopBranding } from '@/lib/public/shop-branding'

export const metadata: Metadata = { title: 'Staff invitation unavailable', robots: { index: false, follow: false }, referrer: 'no-referrer' }

export default async function StaffInviteErrorPage() {
  const { shop_name: shopName } = await getPublicShopBranding()
  return <main className="min-h-screen bg-slate-50 px-5 py-12"><section role="alert" aria-labelledby="staff-invite-error-heading" className="mx-auto max-w-md rounded-2xl border border-red-300 bg-red-50 p-8 text-center">
    <p className="text-xl font-bold text-[#17365d]">{shopName}</p>
    <h1 id="staff-invite-error-heading" className="mt-6 text-2xl font-bold">Branch Admin invitation could not be completed</h1>
    <p className="mt-4 text-sm leading-6 text-slate-600">The invitation may have expired, already been used, or no longer match an authorized branch assignment. Contact your Super Admin to review the invitation. If you already set your password, return to sign in.</p>
    <Link href="/login" className="mt-6 inline-flex min-h-11 items-center justify-center rounded-xl bg-teal-700 px-5 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">Return to sign in</Link>
  </section></main>
}
