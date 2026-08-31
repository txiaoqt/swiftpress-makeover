import Link from 'next/link'
import { SwiftPressWordmark } from '../brand/swiftpress-wordmark'
import { signOutRegisteredCustomerAction } from '../../lib/auth/customer-sign-out'

type CustomerHeaderProps = {
  showBranchLink?: boolean
  variant?: 'default' | 'dashboard'
  activeSubmissionId?: string
}

export function CustomerHeader({
  showBranchLink = true,
  variant = 'default',
  activeSubmissionId,
}: CustomerHeaderProps) {
  if (variant === 'dashboard') {
    return (
      <header className="border-b border-slate-800 bg-[#123f5b] text-white">
        <div className="mx-auto flex w-full max-w-7xl flex-col gap-3 px-5 py-3 sm:flex-row sm:items-center sm:justify-between sm:px-8 lg:px-10">
          <div className="[&_.text-slate-950]:text-white">
            <SwiftPressWordmark />
          </div>

          <nav
            aria-label="Customer navigation"
            className="flex w-full flex-wrap items-center gap-1 sm:w-auto sm:justify-end sm:gap-2"
          >
            <Link
              href="/order/new"
              className="inline-flex min-h-11 items-center justify-center gap-2 rounded-lg px-3 py-2 text-sm font-semibold text-white outline-none transition hover:bg-white/15 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b]"
            >
              <span aria-hidden="true" className="text-lg">☁</span>
              Upload
            </Link>
            <Link
              href="/dashboard"
              className="inline-flex min-h-11 items-center justify-center gap-2 rounded-lg px-3 py-2 text-sm font-semibold text-white outline-none transition hover:bg-white/15 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b]"
            >
              <span aria-hidden="true" className="text-base">▦</span>
              Home
            </Link>
            <Link
              href="/orders"
              className="inline-flex min-h-11 items-center justify-center gap-2 rounded-lg px-3 py-2 text-sm font-semibold text-white outline-none transition hover:bg-white/15 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b]"
            >
              <span aria-hidden="true" className="text-lg">🛒</span>
              Orders
            </Link>
            <span
              aria-disabled="true"
              className="inline-flex min-h-11 cursor-not-allowed items-center justify-center gap-2 rounded-lg px-3 py-2 text-sm font-semibold text-slate-300"
            >
              <span aria-hidden="true" className="text-lg">♟</span>
              Notifications
            </span>
            {showBranchLink ? (
              <Link
                href="/branch-selection"
                className="inline-flex min-h-11 items-center justify-center rounded-lg border border-white/30 px-3 py-2 text-sm font-semibold text-white outline-none transition hover:bg-white/15 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b]"
              >
                Change Branch
              </Link>
            ) : null}
            <form action={signOutRegisteredCustomerAction}>
              {activeSubmissionId ? <input type="hidden" name="activeSubmissionId" value={activeSubmissionId} /> : null}
              <button
                type="submit"
                className="inline-flex min-h-11 items-center justify-center rounded-lg bg-white px-3 py-2 text-sm font-semibold text-[#123f5b] outline-none transition hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b]"
              >
                Sign Out
              </button>
            </form>
          </nav>
        </div>
      </header>
    )
  }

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
            {activeSubmissionId ? <input type="hidden" name="activeSubmissionId" value={activeSubmissionId} /> : null}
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
