'use server'

import { createManualDraft, getManualDraftWorkspace, parseManualDraftCursor } from '../../../../lib/staff/manual-drafts'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { rethrowNavigation } from '@/web/nav'

export async function createManualDraftAction(serviceCode: string, requestId: string) {
  // Keep the unauthenticated/unauthorized redirect outside the business-error catch.
  await requireBranchAdmin()
  try {
    const draft = await createManualDraft(serviceCode, requestId)
    return { ok: true as const, id: draft.id, status: draft.status }
  } catch (error) {
    rethrowNavigation(error)
    return { ok: false as const, message: error instanceof Error ? error.message : 'Manual draft creation is unavailable.' }
  }
}

export async function readManualDraftWorkspaceAction(beforeAt: string | null, beforeId: string | null) {
  await requireBranchAdmin()
  try {
    const cursor = parseManualDraftCursor(beforeAt, beforeId)
    return { ok: true as const, workspace: await getManualDraftWorkspace(cursor) }
  } catch (error) {
    rethrowNavigation(error)
    return { ok: false as const, message: 'The draft list could not be updated. Your saved drafts have been kept.' }
  }
}