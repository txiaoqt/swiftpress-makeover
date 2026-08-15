'use client'

import Link from 'next/link'
import { useActionState } from 'react'

import { GoogleAuthButton } from '../../components/auth/google-auth-button'
import {
  loginAction,
  type LoginActionState,
} from './actions'

const initialState: LoginActionState = {
  status: 'idle',
  message: '',
}

const inputClassName =
  'mt-2 w-full rounded-xl border border-slate-300 bg-white px-4 py-3 text-slate-950 outline-none transition placeholder:text-slate-400 focus:border-teal-700 focus:ring-2 focus:ring-teal-700/20'

export default function LoginPage() {
  const [state, formAction, pending] = useActionState(
    loginAction,
    initialState,
  )

  return (
    <main className="min-h-screen bg-slate-50 px-4 py-10 sm:px-6">
      <div className="mx-auto w-full max-w-md">
        <Link
          href="/"
          className="inline-flex rounded-sm border-b-2 border-teal-500 px-4 text-sm tracking-tight text-teal-800 outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-4"
        >
          Return
        </Link>

        <section
          aria-labelledby="login-heading"
          className="mt-5 rounded-3xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
        >
          <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
            SwiftPress
          </p>

          <h1
            id="login-heading"
            className="mt-2 text-3xl font-bold tracking-tight text-slate-950"
          >
            Sign in
          </h1>

          <p className="mt-3 text-sm leading-6 text-slate-600">
            Use your authorized SwiftPress account to continue.
          </p>

          {state.status === 'error' ? (
            <p
              id="login-error"
              role="alert"
              className="mt-6 rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm font-medium text-red-900"
            >
              {state.message}
            </p>
          ) : null}

          <form action={formAction} className="mt-6 space-y-5">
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
                autoComplete="current-password"
                required
                disabled={pending}
                className={inputClassName}
              />

              <Link
                href="/forgot-password"
                className="mt-2 inline-flex rounded-md text-sm font-semibold text-teal-700 hover:text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
              >
                Forgot password?
              </Link>
            </div>

            <button
              type="submit"
              disabled={pending}
              className="inline-flex min-h-12 w-full items-center justify-center rounded-xl bg-teal-800 px-5 py-3 font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
            >
              {pending ? 'Signing in…' : 'Sign in'}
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

          <p className="mt-3 text-center text-xs leading-5 text-slate-500">
            Google sign-in is available for Registered Customer accounts.
          </p>

          <p className="mt-6 text-center text-sm text-slate-600">
            Need a SwiftPress customer account?{' '}
            <Link
              href="/register"
              className="rounded font-semibold text-teal-800 underline-offset-4 outline-none hover:underline focus-visible:ring-2 focus-visible:ring-teal-700"
            >
              Create an account
            </Link>
          </p>
        </section>
      </div>
    </main>
  )
}