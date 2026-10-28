import { getPublicShopBranding } from '@/lib/public/shop-branding'
import type { Metadata } from 'next'
import { redirect } from 'next/navigation'
import { continueStaffInviteAction } from './actions'

export const dynamic = 'force-dynamic'
export const metadata: Metadata = { title: 'Accept staff invitation', robots: { index: false, follow: false }, referrer: 'no-referrer' }

export default async function StaffInvitePage({ searchParams }: { searchParams: Promise<{ token_hash?: string | string[] }> }) {
  const { shop_name: shopName } = await getPublicShopBranding()
  const params = await searchParams
  const tokenHash = typeof params.token_hash === 'string' ? params.token_hash.trim() : ''
  if (!tokenHash || tokenHash.length > 2048) redirect('/auth/staff-invite/error')
  return <main className="min-h-screen bg-slate-50 px-5 py-12"><section className="mx-auto max-w-md rounded-2xl border border-slate-200 bg-white p-8 shadow-sm">
    <p className="text-xl font-bold text-[#17365d]">{shopName}</p><h1 className="mt-6 text-2xl font-bold">Accept Branch Admin invitation</h1>
    <p className="mt-3 text-sm text-slate-600">Continue to verify your invitation and choose your password.</p>
    <form action={continueStaffInviteAction} className="mt-6"><input type="hidden" name="tokenHash" value={tokenHash}/><button className="min-h-11 w-full rounded-xl bg-teal-700 px-5 font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">Continue</button></form>
  </section></main>
}
