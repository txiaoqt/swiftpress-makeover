import { getPublicShopBranding } from '@/lib/public/shop-branding'
import Link from 'next/link'
import { redirect } from 'next/navigation'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { getBranchAdminContext } from '../../../lib/staff/branch-admin-workspace'
import { requestBranchAdminPasswordResetAction } from './actions'

type AccountPageProps = {
  searchParams: Promise<{ tab?: string | string[]; reset?: string | string[] }>
}

export default async function BranchAdminAccountPage({ searchParams }: AccountPageProps) {
  const { shop_name: shopName } = await getPublicShopBranding()
  const params = await searchParams
  const tabValue = Array.isArray(params.tab) ? params.tab[0] : params.tab
  const activeTab = tabValue === 'password' ? 'password' : 'personal'
  const resetValue = Array.isArray(params.reset) ? params.reset[0] : params.reset
  const [{ supabase }, context] = await Promise.all([requireBranchAdmin(), getBranchAdminContext()])
  const { data: { user }, error: userError } = await supabase.auth.getUser()
  const email = user?.email?.trim()

  if (userError || !email) redirect('/auth/error')

  const tabClass = (tab: typeof activeTab) => `inline-flex min-h-11 items-center justify-center rounded-lg px-5 text-sm font-bold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 ${activeTab === tab ? 'bg-white text-[#19285f] shadow-sm ring-1 ring-slate-200' : 'text-slate-600 hover:bg-white/70 hover:text-[#19285f]'}`

  return <main className="min-h-screen px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto max-w-4xl">
    <header><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Account Settings</h1><p className="mt-2 text-slate-600">View the details connected to your Branch Admin account.</p></header>
    <nav aria-label="Account settings sections" className="mt-6 inline-flex rounded-xl bg-slate-200/70 p-1"><Link href="/staff/account?tab=personal" aria-current={activeTab === 'personal' ? 'page' : undefined} className={tabClass('personal')}>Personal Details</Link><Link href="/staff/account?tab=password" aria-current={activeTab === 'password' ? 'page' : undefined} className={tabClass('password')}>Change Password</Link></nav>
    {activeTab === 'personal' ? <section aria-labelledby="personal-details-heading" className="mt-6 rounded-xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7"><h2 id="personal-details-heading" className="text-2xl font-extrabold text-[#19285f]">Personal Details</h2><p className="mt-1 text-sm text-slate-500">These details are managed through your assigned {shopName} account and branch.</p><dl className="mt-6 grid gap-5 sm:grid-cols-2">
      <div><dt className="text-sm font-semibold text-slate-700">Full name</dt><dd className="mt-2 min-h-11 break-words rounded-lg border border-slate-300 bg-slate-50 px-4 py-3 font-medium text-slate-950">{context.displayName}</dd></div>
      <div><dt className="text-sm font-semibold text-slate-700">Email address</dt><dd className="mt-2 min-h-11 break-words rounded-lg border border-slate-300 bg-slate-50 px-4 py-3 font-medium text-slate-950">{email}</dd></div>
      <div><dt className="text-sm font-semibold text-slate-700">Assigned branch</dt><dd className="mt-2 min-h-11 break-words rounded-lg border border-slate-300 bg-slate-50 px-4 py-3 font-medium text-slate-950">{context.branch.name}</dd></div>
      <div><dt className="text-sm font-semibold text-slate-700">Role</dt><dd className="mt-2 min-h-11 break-words rounded-lg border border-slate-300 bg-slate-50 px-4 py-3 font-medium text-slate-950">Branch Admin</dd></div>
      <div className="sm:col-span-2"><dt className="text-sm font-semibold text-slate-700">Branch address</dt><dd className="mt-2 min-h-11 break-words rounded-lg border border-slate-300 bg-slate-50 px-4 py-3 font-medium text-slate-950">{context.branch.address}</dd></div>
    </dl></section> : <section aria-labelledby="change-password-heading" className="mt-6 rounded-xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7"><h2 id="change-password-heading" className="text-2xl font-extrabold text-[#19285f]">Change Password</h2><p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600">{shopName} will send secure password reset instructions to the email connected to your current account. The established recovery flow will guide you through choosing a new password.</p>
      <dl className="mt-6"><div><dt className="text-sm font-semibold text-slate-700">Current account email</dt><dd className="mt-2 min-h-11 break-words rounded-lg border border-slate-300 bg-slate-50 px-4 py-3 font-medium text-slate-950">{email}</dd></div></dl>
      {resetValue === 'sent' ? <p role="status" className="mt-5 rounded-lg border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm font-semibold text-emerald-800">Password reset instructions were sent to your account email.</p> : resetValue === 'error' ? <p role="alert" className="mt-5 rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm font-semibold text-red-800">{shopName} could not send reset instructions. Please try again.</p> : null}
      <form action={requestBranchAdminPasswordResetAction} className="mt-6"><button type="submit" className="inline-flex min-h-11 items-center justify-center rounded-lg bg-blue-700 px-5 text-sm font-bold text-white outline-none transition-colors hover:bg-blue-800 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">Send reset instructions</button></form>
    </section>}
  </div></main>
}
