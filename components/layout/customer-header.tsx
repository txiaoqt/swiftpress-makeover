import Link from 'next/link'
import { SwiftPressWordmark } from '../brand/swiftpress-wordmark'
import { signOutRegisteredCustomerAction } from '../../lib/auth/customer-sign-out'

type CustomerHeaderProps = {
  showBranchLink?: boolean
}

export function CustomerHeader({
  showBranchLink = true,
}: CustomerHeaderProps) {
  return (
    <header className="border-b border-slate-200 bg-white">
      <div className="mx-auto flex w-full max-w-7xl flex-col gap-4 px-5 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-8 lg:px-10">
        <SwiftPressWordmark />

        <nav
          aria-label="Customer navigation"
          className="flex w-full flex-wrap items-center gap-2 sm:w-auto sm:justify-end"
        >
          {showBranchLink ? (
            <Link
              href="/branch-selection"
              className="inline-flex min-h-11 items-center justify-center rounded-lg px-3 py-2 text-sm font-semibold text-slate-700 outline-none transition hover:bg-slate-100 hover:text-slate-950 focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
            >
              Change branch
            </Link>
          ) : null}

          <form action={signOutRegisteredCustomerAction}>
            <button
              type="submit"
              className="inline-flex min-h-11 items-center justify-center rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-semibold text-slate-800 outline-none transition hover:border-slate-400 hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
            >
              Sign out
            </button>
          </form>
        </nav>
      </div>
    </header>
  )
}