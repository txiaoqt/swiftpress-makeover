
import { notFound } from 'next/navigation'
import Link from 'next/link'

import { ManualDraftEntry } from '../../../../components/staff/manual-draft-entry'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import {
  getManualDraftWorkspace,
  parseManualDraftCursor,
} from '../../../../lib/staff/manual-drafts'

type SearchParams = Promise<
  Record<string, string | string[] | undefined>
>

export default async function CreateManualOrderPage({
  searchParams,
}: {
  searchParams: SearchParams
}) {
  const { branchId } = await requireBranchAdmin()
  const raw = await searchParams

  if (Array.isArray(raw.before_at) || Array.isArray(raw.before_id)) {
    notFound()
  }

  let cursor

  try {
    cursor = parseManualDraftCursor(raw.before_at, raw.before_id)
  } catch {
    notFound()
  }

  const workspace = await getManualDraftWorkspace(cursor)

  return (
    <main className="mx-auto w-full max-w-6xl px-4 py-7 sm:px-6 lg:py-9">
      <Link
        href="/staff/orders"
        className="inline-flex min-h-10 items-center gap-2 text-sm font-semibold text-[#767F90] transition-colors hover:text-[#202D70] focus-visible:rounded-md focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF]"
      >
        <svg
          aria-hidden="true"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinecap="round"
          strokeLinejoin="round"
          className="size-4"
        >
          <path d="m15 18-6-6 6-6" />
        </svg>
        Back to Orders
      </Link>

      <div className="mt-5">
        <h1 className="text-2xl font-bold tracking-tight text-[#111C3C] sm:text-3xl">
          Create Manual Order
        </h1>

        <p className="mt-2 text-sm text-[#767F90]">
          Create and manage printing orders for walk-in customers.
        </p>
      </div>

      <ManualDraftEntry {...workspace} branchId={branchId} />
    </main>
  )
}
