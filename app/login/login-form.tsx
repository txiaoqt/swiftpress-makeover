'use client'

import Link from 'next/link'
import Image from 'next/image'
import { Inter } from 'next/font/google'
import { useActionState } from 'react'

import { GoogleAuthButton } from '../../components/auth/google-auth-button'
import { PasswordInput } from '../../components/auth/password-input'
import {
  loginAction,
  type LoginActionState,
} from './actions'

const initialState: LoginActionState = {
  status: 'idle',
  message: '',
}

const inter = Inter({
  subsets: ['latin'],
  display: 'swap',
})

const inputClassName =
  'mt-1.5 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2.5 text-slate-950 outline-none transition placeholder:text-slate-400 focus:border-blue-900 focus:ring-2 focus:ring-blue-900/15 disabled:cursor-not-allowed disabled:bg-slate-50'

export function LoginForm({ shopName }: { shopName: string }) {
  const portal = process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL
  const staffTitle = portal === 'branch_admin' ? 'Branch Admin sign in'
    : portal === 'super_admin' ? 'Super Admin sign in' : null
  const [state, formAction, pending] = useActionState(
    loginAction,
    initialState,
  )

  return (
    <main
      className={`${inter.className} grid min-h-screen content-center bg-slate-100 px-4 py-8 sm:px-6 sm:py-10 lg:pb-24 lg:pt-12`}
    >
      <div className="mx-auto w-full max-w-md">
        {!staffTitle && <Link
          href="/"
          className="mb-3 inline-flex min-h-10 items-center gap-1.5 rounded-md px-2 text-sm font-semibold text-slate-700 outline-none transition-colors hover:text-blue-600 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
        >
          <span aria-hidden="true">←</span>
          Back to Home
        </Link>}

        <section
          aria-labelledby="login-heading"
          className="rounded-lg border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
        >
          <Link
            href={staffTitle ? '/login' : '/'}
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
            id="login-heading"
            className="mt-5 text-center text-2xl font-bold tracking-tight text-slate-950"
          >
            {staffTitle ?? 'Welcome!'}
          </h1>

          {!staffTitle && <p className="mt-1.5 text-center text-sm text-slate-600">
            Start printing with {shopName}!
          </p>}

          {state.status === 'error' ? (
            <p
              id="login-error"
              role="alert"
              className="mt-5 rounded-lg border border-red-200 bg-red-50 px-3.5 py-3 text-sm font-medium text-red-900"
            >
              {state.message}
            </p>
          ) : null}

          <form action={formAction} className="mt-5 space-y-4">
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
              <div className="flex items-baseline justify-between gap-3">
                <label
                  htmlFor="password"
                  className="text-sm font-semibold text-slate-800"
                >
                  Password
                </label>

                <Link
                  href="/forgot-password"
                  className="shrink-0 rounded-sm text-sm font-semibold text-blue-900 no-underline decoration-2 underline-offset-4 outline-none transition-colors hover:text-blue-500 hover:underline focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
                >
                  Forgot password?
                </Link>
              </div>

              <PasswordInput
                id="password"
                name="password"
                visibilityLabel="password"
                autoComplete="current-password"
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
              {pending ? 'Signing in…' : 'Sign in'}
            </button>
          </form>

          {!staffTitle && <>
          <div className="my-5 flex items-center gap-3" aria-hidden="true">
            <div className="h-px flex-1 bg-slate-200" />
            <span className="text-xs font-medium uppercase tracking-wide text-slate-500">
              or
            </span>
            <div className="h-px flex-1 bg-slate-200" />
          </div>

          <GoogleAuthButton />

          <p className="mt-5 text-center text-sm text-slate-600">
            Don&apos;t have an account?{' '}
            <Link
              href="/register"
              className="rounded-sm font-semibold text-blue-900 no-underline decoration-2 underline-offset-4 outline-none transition-colors hover:text-blue-500 hover:underline focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
            >
              Sign up
            </Link>
          </p>
          </>}
        </section>
      </div>
    </main>
  )
}
