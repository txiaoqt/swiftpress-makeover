import Link from 'next/link'
import { Inter } from 'next/font/google'

import { CustomerHeader } from '../../components/layout/customer-header'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'

const inter = Inter({
  subsets: ['latin'],
  display: 'swap',
})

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
  const { supabase } = await requireRegisteredCustomer()
  const {
    data: { user },
  } = await supabase.auth.getUser()

  const fullName = getFullName(user?.user_metadata)
  const email = user?.email?.trim() || 'Not available'

  return (
    <div className={inter.className}>
      <CustomerHeader variant="dashboard" activeItem="account" />

      <main className="min-h-screen bg-[#edf1ff] px-5 py-8 sm:px-8 sm:py-10">
        <div className="mx-auto w-full max-w-2xl">
          <section aria-labelledby="account-heading">
            <h1
              id="account-heading"
              className="text-3xl font-bold tracking-tight text-[#1f306f] sm:text-4xl"
            >
              Account Settings
            </h1>
            <p className="mt-2 text-base text-slate-700">
              View the information connected to your signed-in SwiftPress account.
            </p>

            <nav
              aria-label="Account settings"
              className="mt-5 flex flex-wrap gap-2 border-b border-slate-300"
            >
              <a
                href="#personal-details"
                aria-current="page"
                className="inline-flex min-h-10 items-center border-b-2 border-[#31559d] px-3 py-2 text-sm font-semibold text-[#1f306f] outline-none transition-colors hover:text-blue-700 focus-visible:rounded-md focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2"
              >
                Personal Details
              </a>
              <Link
                href="/forgot-password"
                className="inline-flex min-h-10 items-center border-b-2 border-transparent px-3 py-2 text-sm font-semibold text-slate-600 outline-none transition-colors hover:border-blue-300 hover:text-blue-700 focus-visible:rounded-md focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2"
              >
                Change Password
              </Link>
            </nav>
          </section>

          <section
            id="personal-details"
            aria-labelledby="personal-details-heading"
            className="mt-6 rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-6"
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
            className="mt-4 rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:flex sm:items-center sm:justify-between sm:gap-6 sm:p-6"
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

            <Link
              href="/forgot-password"
              className="mt-4 inline-flex min-h-11 w-full items-center justify-center rounded-lg bg-[#123f5b] px-5 py-2.5 font-semibold text-white outline-none transition-colors hover:bg-[#0d334b] focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2 sm:mt-0 sm:w-auto sm:shrink-0"
              style={{ color: '#ffffff' }}
            >
              Change password
            </Link>
          </section>
        </div>
      </main>
    </div>
  )
}
