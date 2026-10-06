import { getPublicShopBranding } from '@/lib/public/shop-branding'
import type { Metadata } from 'next'
import { redirect } from 'next/navigation'

import {
  continuePasswordRecoveryAction,
} from './actions'

export const dynamic = 'force-dynamic'

export const metadata: Metadata = {
  title:
    'Continue password recovery',
  robots: {
    index: false,
    follow: false,
  },
  referrer: 'no-referrer',
}

type RecoveryPageProps = {
  searchParams: Promise<{
    token_hash?:
      | string
      | string[]
  }>
}

export default async function RecoveryPage({
  searchParams,
}: RecoveryPageProps) {
  const { shop_name: shopName } = await getPublicShopBranding()
  const params = await searchParams

  const tokenHash =
    typeof params.token_hash ===
    'string'
      ? params.token_hash.trim()
      : ''

  if (
    !tokenHash ||
    tokenHash.length > 2048
  ) {
    redirect('/forgot-password')
  }

  return (
    <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
      <div className="mx-auto w-full max-w-md">
        <div className="mb-8 text-center">
          <p className="text-2xl font-bold tracking-tight text-slate-950">
            {shopName}
          </p>

          <h1 className="mt-8 text-3xl font-bold tracking-tight text-slate-950">
            Continue password recovery
          </h1>

          <p className="mt-3 text-sm leading-6 text-slate-600">
            Confirm that you want to
            continue resetting the password
            for your {shopName} account.
          </p>
        </div>

        <section
          aria-labelledby="recovery-confirmation-heading"
          className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
        >
          <h2
            id="recovery-confirmation-heading"
            className="text-lg font-semibold text-slate-950"
          >
            Password recovery
          </h2>

          <p className="mt-3 text-sm leading-6 text-slate-600">
            Your reset link has been
            received. Continue below to
            securely verify it and choose a
            new password.
          </p>

          <form
            action={
              continuePasswordRecoveryAction
            }
            className="mt-6"
          >
            <input
              type="hidden"
              name="tokenHash"
              value={tokenHash}
            />

            <button
              type="submit"
              className="inline-flex w-full items-center justify-center rounded-xl bg-teal-700 px-5 py-3 text-sm font-semibold text-white transition hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
            >
              Continue password reset
            </button>
          </form>

          <p className="mt-4 text-xs leading-5 text-slate-500">
            If you did not request this
            password reset, you can safely
            close this page.
          </p>
        </section>
      </div>
    </main>
  )
}