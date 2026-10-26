import 'server-only'
import { requireBranchAdmin } from '../auth/branch-admin'
import { createAdminClient } from '../supabase/admin'
import { isManualDraftId } from './manual-drafts'
import { createManualLinkEvidence, recoverManualLinkToken } from './manual-link-crypto'
import { manualRecord } from './manual-contract'
import type { ManualUploadLink } from './manual-upload-link'

/** No caller-supplied actor, secret, ciphertext, deadline or capability identity. */
export async function manualLinkForStaff(submissionId: string, create: boolean): Promise<ManualUploadLink | null> {
  if (!isManualDraftId(submissionId)) throw new Error('Manual upload links unavailable.')
  const { supabase, branchId } = await requireBranchAdmin()
  const { data: user, error: userError } = await supabase.auth.getUser()
  if (userError || !user.user || !isManualDraftId(user.user.id)) throw new Error('Manual upload access unavailable.')
  // Encrypt before the one activation transaction. No active digest-only interval.
  const candidate = create ? createManualLinkEvidence(submissionId) : null
  const admin = createAdminClient()
  const args = { p_submission_id: submissionId, p_actor_id: user.user.id, p_create: create,
    p_capability_id: candidate?.capabilityId ?? null, p_digest: candidate?.digest ?? null, p_ciphertext: candidate?.ciphertext ?? null }
  const { data, error } = await admin.rpc('manual_upload_link_envelope', args)
  if (error) throw new Error('Secure upload credential unavailable. Refresh to reconcile the existing result.')
  if (data === null) return null
  if (!manualRecord(data) || data.submission_id !== submissionId || data.branch_id !== branchId ||
      !isManualDraftId(data.capability_id) || typeof data.ciphertext !== 'string' || typeof data.digest !== 'string' ||
      typeof data.expires_at !== 'string' || typeof data.database_now !== 'string') throw new Error('Secure upload credential unavailable.')
  const token = recoverManualLinkToken(submissionId, data.capability_id, data.ciphertext, data.digest)
  // A second protected read fences decryption against Leave, assignment and expiry.
  const final = await admin.rpc('manual_upload_link_envelope', { ...args, p_create: false, p_capability_id: null, p_digest: null, p_ciphertext: null })
  if (final.error) throw new Error('Secure upload credential unavailable.')
  if (final.data === null) return null
  if (!manualRecord(final.data) || final.data.capability_id !== data.capability_id || final.data.ciphertext !== data.ciphertext ||
      final.data.digest !== data.digest || final.data.expires_at !== data.expires_at || final.data.branch_id !== branchId ||
      final.data.submission_id !== submissionId || typeof final.data.database_now !== 'string' ||
      !Number.isFinite(Date.parse(final.data.database_now)) || !Number.isFinite(Date.parse(data.expires_at)) ||
      Date.parse(data.expires_at) <= Date.parse(final.data.database_now) ||
      Date.parse(data.expires_at) - Date.parse(final.data.database_now) > 15 * 60_000) throw new Error('Secure upload credential unavailable.')
  return { capabilityId: data.capability_id, token, expiresAt: data.expires_at, databaseNow: final.data.database_now }
}
