'use client'

import Link from 'next/link'
import { useActionState } from 'react'
import {
  requestPasswordResetAction,
  type ForgotPasswordActionState,
} from './actions'

const initialState: ForgotPasswordActionState = {
  status: 'idle',
  message: '',
}

export default function ForgotPasswordPage() {
  const [state, formAction, pending] = useActionState(
    requestPasswordResetAction,
    initialState,
  )

  return (
    <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
      <div className="mx-auto w-full max-w-md">
        <div className="mb-8 text-center">
          <Link
            href="/"
            className="inline-flex rounded-md text-2xl font-bold tracking-tight text-slate-950 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-4"
          >
            SwiftPress
          </Link>

          <h1 className="mt-8 text-3xl font-bold tracking-tight text-slate-950">
            Forgot your password?
          </h1>

          <p className="mt-3 text-sm leading-6 text-slate-600">
            Enter the email address connected to your
            Registered Customer account. SwiftPress will send
            password-reset instructions when the account is
            eligible.
          </p>
        </div>

        <section
          aria-labelledby="password-recovery-heading"
          className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
        >
          <h2
            id="password-recovery-heading"
            className="text-lg font-semibold text-slate-950"
          >
            Request password reset
          </h2>

          <p className="mt-2 text-sm leading-6 text-slate-600">
            If a previous reset link is invalid or expired,
            request a new one below.
          </p>

          <form action={formAction} className="mt-6 space-y-5">
            <div>
              <label
                htmlFor="recovery-email"
                className="block text-sm font-medium text-slate-800"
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
                className="mt-2 w-full rounded-xl border border-slate-300 bg-white px-4 py-3 text-base text-slate-950 outline-none transition focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20"
              />

              <p
                id="recovery-email-help"
                className="mt-2 text-xs leading-5 text-slate-500"
              >
                Use the email address associated with your
                SwiftPress account.
              </p>
            </div>

            {state.message ? (
              <div
                role={
                  state.status === 'error'
                    ? 'alert'
                    : 'status'
                }
                aria-live="polite"
                className="rounded-xl bg-slate-100 px-4 py-3 text-sm leading-6 text-slate-700"
              >
                {state.message}
              </div>
            ) : null}

            <button
              type="submit"
              disabled={pending}
              className="inline-flex w-full items-center justify-center rounded-xl bg-teal-700 px-5 py-3 text-sm font-semibold text-white transition hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
            >
              {pending
                ? 'Sending reset instructions...'
                : 'Send reset instructions'}
            </button>
          </form>

          <div className="mt-6 border-t border-slate-200 pt-6 text-center">
            <Link
              href="/login"
              className="rounded-md text-sm font-semibold text-teal-700 hover:text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
            >
              Return to sign in
            </Link>
          </div>
        </section>
      </div>
    </main>
  )
}