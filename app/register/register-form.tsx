'use client'

import Link from 'next/link'
import Image from 'next/image'
import { Inter } from 'next/font/google'
import { useActionState } from 'react'
import { GoogleAuthButton } from '../../components/auth/google-auth-button'
import { PasswordInput } from '../../components/auth/password-input'

import {
  registerAction,
  type RegisterActionState,
} from './actions'

const initialState: RegisterActionState = {
  status: 'idle',
  message: '',
}

const inter = Inter({
  subsets: ['latin'],
  display: 'swap',
})

const inputClassName =
  'mt-1.5 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2.5 text-slate-950 outline-none transition placeholder:text-slate-400 focus:border-blue-900 focus:ring-2 focus:ring-blue-900/15 disabled:cursor-not-allowed disabled:bg-slate-50'

export function RegisterForm({ shopName }: { shopName: string }) {
  const [state, formAction, pending] = useActionState(
    registerAction,
    initialState,
  )

  return (
    <main
      className={`${inter.className} grid min-h-screen content-center bg-slate-100 px-4 py-8 sm:px-6 sm:py-10 lg:pb-24 lg:pt-12`}
    >
      <div className="mx-auto w-full max-w-md">
        <Link
          href="/"
          className="mb-3 inline-flex min-h-10 items-center gap-1.5 rounded-md px-2 text-sm font-semibold text-slate-700 outline-none transition-colors hover:text-blue-600 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
        >
          <span aria-hidden="true">←</span>
          Back to Home
        </Link>

        <section
          aria-labelledby="register-heading"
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
            id="register-heading"
            className="mt-5 text-center text-2xl font-bold tracking-tight text-slate-950"
          >
            Create your account
          </h1>

          <p className="mt-1.5 text-center text-sm text-slate-600">
            Start printing with {shopName}!
          </p>

          {state.status === 'success' ? (
            <div
              role="status"
              className="mt-5 rounded-lg border border-emerald-200 bg-emerald-50 p-4"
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
                className="mt-5 inline-flex min-h-11 items-center justify-center rounded-lg bg-blue-950 px-5 py-2.5 font-semibold !text-white outline-none transition hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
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
                  className="mt-5 rounded-lg border border-red-200 bg-red-50 px-3.5 py-3 text-sm font-medium text-red-900"
                >
                  {state.message}
                </p>
              ) : null}

              <form action={formAction} className="mt-5 space-y-4">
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

                  <PasswordInput
                    id="password"
                    name="password"
                    visibilityLabel="password"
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

                  <PasswordInput
                    id="confirmPassword"
                    name="confirmPassword"
                    visibilityLabel="confirmation password"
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
                  className="inline-flex min-h-11 w-full items-center justify-center rounded-lg bg-blue-950 px-5 py-2.5 font-semibold text-white outline-none transition hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
                >
                  {pending ? 'Creating account…' : 'Create account'}
                </button>
              </form>

              <div className="my-5 flex items-center gap-3" aria-hidden="true">
                <div className="h-px flex-1 bg-slate-200" />
                <span className="text-xs font-medium uppercase tracking-wide text-slate-500">
                  or
                </span>
                <div className="h-px flex-1 bg-slate-200" />
              </div>

              <GoogleAuthButton />

              <p className="mt-5 text-center text-sm text-slate-600">
                Already have an account?{' '}
                <Link
                  href="/login"
                  className="rounded-sm font-semibold text-blue-900 no-underline decoration-2 underline-offset-4 outline-none transition-colors hover:text-blue-500 hover:underline focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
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
