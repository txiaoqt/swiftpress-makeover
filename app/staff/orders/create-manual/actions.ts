'use server'

import { createManualDraft } from '../../../../lib/staff/manual-drafts'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { unstable_rethrow } from 'next/navigation'

export async function createManualDraftAction(serviceCode: string, requestId: string) {
  // Keep Next's unauthenticated/unauthorized redirect outside the business-error catch.
  await requireBranchAdmin()
  try {
    const draft = await createManualDraft(serviceCode, requestId)
    return { ok: true as const, id: draft.id, status: draft.status }
  } catch (error) {
    unstable_rethrow(error)
    return { ok: false as const, message: error instanceof Error ? error.message : 'Manual draft creation is unavailable.' }
  }
}
