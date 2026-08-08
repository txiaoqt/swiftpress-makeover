'use client'

import Link from 'next/link'
import { useActionState } from 'react'
import { GoogleAuthButton } from '../../components/auth/google-auth-button'

import {
  registerAction,
  type RegisterActionState,
} from './actions'

const initialState: RegisterActionState = {
  status: 'idle',
  message: '',
}

const inputClassName =
  'mt-2 w-full rounded-xl border border-slate-300 bg-white px-4 py-3 text-slate-950 outline-none transition placeholder:text-slate-400 focus:border-teal-700 focus:ring-2 focus:ring-teal-700/20'

export default function RegisterPage() {
  const [state, formAction, pending] = useActionState(
    registerAction,
    initialState,
  )

  return (
    <main className="min-h-screen bg-slate-50 px-4 py-10 sm:px-6">
      <div className="mx-auto w-full max-w-md">
        <Link
          href="/"
          className="inline-flex rounded-sm text-2sm tracking-tight text-teal-800 outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-4 border-b-2 border-teal-500 px-4"
        >
          return
        </Link>

        <section
          aria-labelledby="register-heading"
          className="mt-5 rounded-3xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
        >
          <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
            Registered Customer
          </p>

          <h1
            id="register-heading"
            className="mt-2 text-3xl font-bold tracking-tight text-slate-950"
          >
            Create your account
          </h1>

          <p className="mt-3 text-sm leading-6 text-slate-600">
            Create a SwiftPress customer account. You will verify your email
            address before signing in.
          </p>

          {state.status === 'success' ? (
            <div
              role="status"
              className="mt-6 rounded-2xl border border-emerald-200 bg-emerald-50 p-4"
            >
              <p className="font-medium text-emerald-950">
                {state.message}
              </p>

              <p className="mt-2 text-sm leading-6 text-emerald-900">
                Open the verification message sent to your email address.
                After verification, use your email and password to sign in.
              </p>

              <Link
                href="/login"
                className="mt-5 inline-flex min-h-11 items-center justify-center rounded-xl bg-teal-800 px-5 py-2.5 font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"
              >
                Continue to sign in
              </Link>
            </div>
          ) : (
            <>
              {state.status === 'error' ? (
                <p
                  id="register-error"
                  role="alert"
                  className="mt-6 rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm font-medium text-red-900"
                >
                  {state.message}
                </p>
              ) : null}

              <form action={formAction} className="mt-6 space-y-5">
                <div>
                  <label
                    htmlFor="fullName"
                    className="text-sm font-semibold text-slate-800"
                  >
                    Full name
                  </label>

                  <input
                    id="fullName"
                    name="fullName"
                    type="text"
                    autoComplete="name"
                    required
                    disabled={pending}
                    className={inputClassName}
                  />
                </div>

                <div>
                  <label
                    htmlFor="email"
                    className="text-sm font-semibold text-slate-800"
                  >
                    Email address
                  </label>

                  <input
                    id="email"
                    name="email"
                    type="email"
                    autoComplete="email"
                    required
                    disabled={pending}
                    className={inputClassName}
                  />
                </div>

                <div>
                  <label
                    htmlFor="password"
                    className="text-sm font-semibold text-slate-800"
                  >
                    Password
                  </label>

                  <input
                    id="password"
                    name="password"
                    type="password"
                    autoComplete="new-password"
                    minLength={6}
                    required
                    disabled={pending}
                    className={inputClassName}
                  />

                  <p className="mt-2 text-xs leading-5 text-slate-500">
                    Use at least 6 characters.
                  </p>
                </div>

                <div>
                  <label
                    htmlFor="confirmPassword"
                    className="text-sm font-semibold text-slate-800"
                  >
                    Confirm password
                  </label>

                  <input
                    id="confirmPassword"
                    name="confirmPassword"
                    type="password"
                    autoComplete="new-password"
                    minLength={6}
                    required
                    disabled={pending}
                    className={inputClassName}
                  />
                </div>

                <button
                  type="submit"
                  disabled={pending}
                  className="inline-flex min-h-12 w-full items-center justify-center rounded-xl bg-teal-800 px-5 py-3 font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
                >
                  {pending ? 'Creating account…' : 'Create account'}
                </button>
              </form>

              <div className="my-6 flex items-center gap-3">
                <div className="h-px flex-1 bg-slate-200" />
                <span className="text-xs font-medium uppercase tracking-wide text-slate-500">
                  or
                </span>
                <div className="h-px flex-1 bg-slate-200" />
              </div>

              <GoogleAuthButton />

              <p className="mt-6 text-center text-sm text-slate-600">
                Already have a SwiftPress account?{' '}
                <Link
                  href="/login"
                  className="rounded font-semibold text-teal-800 underline-offset-4 outline-none hover:underline focus-visible:ring-2 focus-visible:ring-teal-700"
                >
                  Sign in
                </Link>
              </p>
            </>
          )}
        </section>
      </div>
    </main>
  )
}