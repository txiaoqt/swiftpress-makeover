'use client'

import Image from 'next/image'
import Link from 'next/link'
import { Inter } from 'next/font/google'
import { useActionState } from 'react'
import {
  requestPasswordResetAction,
  type ForgotPasswordActionState,
} from './actions'

const initialState: ForgotPasswordActionState = {
  status: 'idle',
  message: '',
}

const inter = Inter({
  subsets: ['latin'],
  display: 'swap',
})

const inputClassName =
  'mt-1.5 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2.5 text-slate-950 outline-none transition placeholder:text-slate-400 focus:border-blue-900 focus:ring-2 focus:ring-blue-900/15 disabled:cursor-not-allowed disabled:bg-slate-50'

export function ForgotPasswordForm({ shopName }: { shopName: string }) {
  const [state, formAction, pending] = useActionState(
    requestPasswordResetAction,
    initialState,
  )

  return (
    <main
      className={`${inter.className} grid min-h-screen content-center bg-slate-100 px-4 py-8 sm:px-6 sm:py-10 lg:pb-24 lg:pt-12`}
    >
      <div className="mx-auto w-full max-w-md">
        <Link
          href="/login"
          className="mb-3 inline-flex min-h-10 items-center gap-1.5 rounded-md px-2 text-sm font-semibold text-slate-700 outline-none transition-colors hover:text-blue-600 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
        >
          <span aria-hidden="true">←</span>
          Back to Sign In
        </Link>

        <section
          aria-labelledby="password-recovery-heading"
          className="rounded-lg border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
        >
          <Link
            href="/"
            aria-label={`${shopName} home`}
            className="mx-auto flex w-fit items-center gap-2 rounded-md px-1 outline-none focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
          >
            <Image
              src="/branding/swiftpress-logo.png"
              alt=""
              width={44}
              height={44}
              priority
            />
            <span className="text-xl font-bold tracking-tight text-[#123f5a]">
              {shopName}
            </span>
          </Link>

          <h1
            id="password-recovery-heading"
            className="mt-5 text-center text-2xl font-bold tracking-tight text-slate-950"
          >
            Forgot your password?
          </h1>

          <p className="mt-1.5 text-center text-sm leading-6 text-slate-600">
            Enter the email address connected to your Registered Customer
            account. {shopName} will send password-reset instructions when the
            account is eligible.
          </p>

          <form action={formAction} className="mt-5 space-y-4">
            <div>
              <label
                htmlFor="recovery-email"
                className="text-sm font-semibold text-slate-800"
              >
                Email address
              </label>

              <input
                id="recovery-email"
                name="email"
                type="email"
                autoComplete="email"
                required
                aria-describedby="recovery-email-help"
                className={inputClassName}
              />

              <p
                id="recovery-email-help"
                className="mt-2 text-xs leading-5 text-slate-500"
              >
                Use the email address associated with your {shopName} account.
              </p>
            </div>

            {state.message ? (
              <div
                role={state.status === 'error' ? 'alert' : 'status'}
                aria-live="polite"
                className={`rounded-lg border px-3.5 py-3 text-sm font-medium leading-6 ${
                  state.status === 'error'
                    ? 'border-red-200 bg-red-50 text-red-900'
                    : 'border-emerald-200 bg-emerald-50 text-emerald-950'
                }`}
              >
                {state.message}
              </div>
            ) : null}

            <button
              type="submit"
              disabled={pending}
              className="inline-flex min-h-11 w-full items-center justify-center rounded-lg bg-blue-950 px-5 py-2.5 font-semibold text-white outline-none transition hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
            >
              {pending
                ? 'Sending reset instructions...'
                : 'Send reset instructions'}
            </button>
          </form>
        </section>
      </div>
    </main>
  )
}
