import Link from '@/web/link'
import { CustomerAccountMenu } from '../../components/layout/customer-account-menu'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { Suspense } from 'react'

import { CustomerHeader } from '../../components/layout/customer-notification-header'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { ChangePasswordDialog } from './change-password-dialog'

function getFullName(metadata: Record<string, unknown> | undefined) {
  const candidates = [metadata?.full_name, metadata?.name]

  for (const candidate of candidates) {
    if (typeof candidate === 'string' && candidate.trim()) {
      return candidate.trim()
    }
  }

  return 'Not available'
}

export default async function AccountPage() {
  const [{ shop_name: shopName }, { supabase }] = await Promise.all([getPublicShopBranding(), requireRegisteredCustomer()])

  return (
    <div className="font-inter">
      <CustomerHeader variant="dashboard" activeItem="account" />

      <main className="min-h-screen bg-[#edf1ff] px-4 py-5 sm:px-8 sm:py-10">
        <div className="mx-auto w-full max-w-2xl">
          <section aria-labelledby="account-heading">
            <h1
              id="account-heading"
              className="text-[1.75rem] font-bold tracking-tight text-[#1f306f] sm:text-4xl"
            >
              Account Settings
            </h1>
            <p className="mt-2 text-base text-slate-700">
              View the information connected to your signed-in {shopName} account.
            </p>

          </section>

          <Suspense fallback={<p role="status" className="mt-5 text-sm text-slate-600">Loading account details…</p>}>
            <AccountDetails shopName={shopName} supabase={supabase} />
          </Suspense>
          <Link href="/branch-selection" className="mt-4 flex min-h-11 items-center justify-between rounded-lg border border-slate-200 bg-white px-4 py-3 font-semibold text-[#1f306f] sm:hidden">
            Change branch <span aria-hidden="true">→</span>
          </Link>
          <CustomerAccountMenu shopName={shopName} active signOutOnly />
        </div>
      </main>
    </div>
  )
}

async function AccountDetails({ shopName, supabase }: {
  shopName: string
  supabase: Awaited<ReturnType<typeof requireRegisteredCustomer>>['supabase']
}) {
  const { data: { user } } = await supabase.auth.getUser()
  const fullName = getFullName(user?.user_metadata)
  const email = user?.email?.trim() || 'Not available'

  return (
    <>
      <section
        id="personal-details"
        aria-labelledby="personal-details-heading"
        className="mt-5 rounded-lg border border-slate-200 bg-white p-4 shadow-sm sm:p-6"
      >
        <h2
          id="personal-details-heading"
          className="text-xl font-bold tracking-tight text-[#1f306f]"
        >
          Personal Details
        </h2>

        <dl className="mt-5 grid gap-4 sm:grid-cols-2">
          <div>
            <dt className="text-sm font-semibold text-slate-700">Full name</dt>
            <dd className="mt-1.5 min-h-11 break-words rounded-lg border border-slate-300 bg-slate-50 px-3.5 py-2.5 font-medium text-slate-950">
              {fullName}
            </dd>
          </div>
          <div>
            <dt className="text-sm font-semibold text-slate-700">Email address</dt>
            <dd className="mt-1.5 min-h-11 break-words rounded-lg border border-slate-300 bg-slate-50 px-3.5 py-2.5 font-medium text-slate-950">
              {email}
            </dd>
          </div>
        </dl>
      </section>

      <section
        aria-labelledby="security-heading"
        className="mt-4 rounded-lg border border-slate-200 bg-white p-4 shadow-sm sm:flex sm:items-center sm:justify-between sm:gap-6 sm:p-6"
      >
        <div>
          <h2
            id="security-heading"
            className="text-xl font-bold tracking-tight text-[#1f306f]"
          >
            Security
          </h2>
          <p className="mt-1 text-sm leading-6 text-slate-600">
            Update your password to help keep your account secure.
          </p>
        </div>

        <ChangePasswordDialog shopName={shopName} email={email} />
      </section>
    </>
  )
}
