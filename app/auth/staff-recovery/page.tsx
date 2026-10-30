import type { Metadata } from 'next'
import { redirect } from 'next/navigation'
import { continueStaffRecoveryAction } from '../staff-invite/actions'

export const dynamic = 'force-dynamic'
export const metadata: Metadata = { title: 'Recover staff onboarding', robots: { index: false, follow: false }, referrer: 'no-referrer' }

export default async function StaffRecoveryPage({ searchParams }: { searchParams: Promise<{ token_hash?: string | string[] }> }) {
  const params = await searchParams
  const token = typeof params.token_hash === 'string' ? params.token_hash.trim() : ''
  if (!token || token.length > 2048) redirect('/auth/staff-invite/error')
  return <main className="min-h-screen bg-slate-50 px-5 py-12"><section className="mx-auto max-w-md rounded-xl bg-white p-8 shadow-sm">
    <h1 className="text-2xl font-bold">Complete Branch Admin onboarding</h1>
    <p className="mt-3 text-sm leading-6">Continue to verify your Super Admin-authorized recovery. Then choose your password, sign out and sign in separately with your staff email and password.</p>
    <form action={continueStaffRecoveryAction} className="mt-6"><input type="hidden" name="tokenHash" value={token}/><button className="min-h-11 rounded-lg bg-teal-700 px-5 font-semibold text-white">Continue securely</button></form>
  </section></main>
}
