import { notFound } from 'next/navigation'
import Link from 'next/link'

import { ManualDraftEntry } from '../../../../components/staff/manual-draft-entry'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { getManualDraftWorkspace, parseManualDraftCursor } from '../../../../lib/staff/manual-drafts'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

export default async function CreateManualOrderPage({ searchParams }: { searchParams: SearchParams }) {
  const { branchId } = await requireBranchAdmin()
  const raw = await searchParams
  if (Array.isArray(raw.before_at) || Array.isArray(raw.before_id)) notFound()
  let cursor
  try {
    cursor = parseManualDraftCursor(raw.before_at, raw.before_id)
  } catch {
    notFound()
  }

  const workspace = await getManualDraftWorkspace(cursor)
  return <main className="mx-auto max-w-5xl px-4 py-8"><Link href="/staff/orders" className="text-blue-700 underline focus-visible:ring-2 focus-visible:ring-blue-700">Back to Orders</Link><h1 className="mt-5 text-3xl font-bold text-[#19285f]">Create Manual Order</h1><ManualDraftEntry {...workspace} branchId={branchId} /></main>
}
