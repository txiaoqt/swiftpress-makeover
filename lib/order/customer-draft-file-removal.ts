import 'server-only'
import { retainDraftFileForUnresolvedWrites } from '../files/draft-write-safety'
import { matchesDraftObject } from '../files/draft-object-identity'

import { createAdminClient } from '../supabase/admin'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
const stagePath = /^walk-in\/([0-9a-f-]{36})\/([0-9a-f-]{36})\/([1-9][0-9]*)$/

/** removed/already_removed describe logical metadata, never physical erasure. */
export type FileRemovalStatus =
  | 'removed' | 'already_removed' | 'protected' | 'retryable' | 'unavailable'

type Identity = {
  file_id: string
  submission_id: string
  file_sequence: number
  storage_scope: 'registered' | 'walk_in_temporary'
  original_bucket: 'order-files'
  original_object_path: string
  preview_bucket: 'order-files' | null
  preview_object_path: string | null
}

function record(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function identity(value: unknown, actor: Actor, submissionId: string, fileId: string): Identity | null {
  if (!record(value) || value.file_id !== fileId || value.submission_id !== submissionId ||
      !Number.isSafeInteger(value.file_sequence) || Number(value.file_sequence) < 1 ||
      value.original_bucket !== 'order-files' ||
      (value.storage_scope !== 'registered' && value.storage_scope !== 'walk_in_temporary') ||
      typeof value.original_object_path !== 'string') return null

  const sequence = Number(value.file_sequence)
  const original = value.original_object_path
  const expected = actor.kind === 'registered'
    ? `registered/${actor.customerId}/${submissionId}/${sequence}`
    : `walk-in/${actor.sessionId}/${submissionId}/${sequence}`
  if (!matchesDraftObject(original, expected) ||
      (actor.kind === 'registered' && value.storage_scope !== 'registered') ||
      (actor.kind === 'guest' && value.storage_scope !== 'walk_in_temporary')) return null
  const expectedPreview = `validation-previews/registered/${submissionId}/${fileId}.pdf`
  if ((value.preview_bucket === null && value.preview_object_path !== null) ||
      (value.preview_bucket !== null && value.preview_bucket !== 'order-files') ||
      (value.preview_object_path !== null && !matchesDraftObject(value.preview_object_path, expectedPreview))) return null

  return value as Identity
}

type Actor =
  | { kind: 'registered'; customerId: string }
  | { kind: 'guest'; sessionId: string; token: string }

function argumentsFor(actor: Actor, submissionId: string, fileId: string) {
  return actor.kind === 'registered'
    ? { p_customer_id: actor.customerId, p_submission_id: submissionId, p_file_id: fileId }
    : { p_session_id: actor.sessionId, p_access_token: actor.token,
        p_submission_id: submissionId, p_file_id: fileId }
}

/** Version 2 describes logical removal only and never returns deletion paths. */
function logicalRemoval(value: Record<string, unknown>, submissionId: string, fileId: string): boolean {
  return Object.keys(value).sort().join(',') === 'cleanup_pending,file_id,logical_removed,physical_deleted,protocol,status,submission_id'
    && value.protocol === 2 && value.status === 'logical_removed' && value.logical_removed === true
    && value.submission_id === submissionId && value.file_id === fileId
    && value.cleanup_pending === true && value.physical_deleted === false
}

async function cleanupPrepared(
  actor: Actor, submissionId: string, fileId: string,
  prepared: unknown,
): Promise<FileRemovalStatus> {
  const target = identity(prepared, actor, submissionId, fileId)
  if (!target) return 'retryable'
  if (await retainDraftFileForUnresolvedWrites(submissionId, fileId, [target.original_object_path, target.preview_object_path])) return 'retryable'
  // prepare already recorded logical removal. Keep all identity metadata for
  // the trusted exact-version authority; no flag or catalog absence authorizes
  // physical deletion or legacy metadata finalization.
  return 'removed'

}

export async function removeCustomerDraftFile(
  actor: Actor, submissionId: string, fileId: string,
): Promise<FileRemovalStatus> {
  if (!uuid.test(submissionId) || !uuid.test(fileId) ||
      (actor.kind === 'registered' && !uuid.test(actor.customerId)) ||
      (actor.kind === 'guest' && !uuid.test(actor.sessionId))) return 'unavailable'
  const admin = createAdminClient()
  const rpc = actor.kind === 'registered'
    ? 'prepare_registered_customer_draft_file_removal'
    : 'prepare_guest_draft_file_removal'
  let prepared
  try {
    prepared = await admin.rpc(rpc, argumentsFor(actor, submissionId, fileId))
  } catch {
    return 'retryable'
  }
  if (prepared.error) return prepared.error.code === '28000' ? 'unavailable' : 'retryable'
  if (!record(prepared.data)) return 'retryable'
  if (logicalRemoval(prepared.data, submissionId, fileId)) return 'removed'
  if (prepared.data.status === 'already_removed') return 'already_removed'
  if (prepared.data.status === 'protected') {
    // CR-08: only a completed document analysis may use the separate protected
    // transaction. Photo/Tarpaulin and all other protected states stay denied.
    const analyzedRpc = actor.kind === 'registered'
      ? 'prepare_registered_customer_analyzed_file_removal'
      : 'prepare_guest_analyzed_file_removal'
    let analyzed
    try {
      analyzed = await admin.rpc(analyzedRpc, argumentsFor(actor, submissionId, fileId))
    } catch {
      return 'retryable'
    }
    if (analyzed.error) {
      if (analyzed.error.code === '28000') return 'unavailable'
      // Application-first rollout: the original RPC already established that
      // removal is protected. If CR-08 is not installed yet, keep that denial.
      if (analyzed.error.code === 'PGRST202' || analyzed.error.code === '42883') return 'protected'
      return 'retryable'
    }
    if (!record(analyzed.data)) return 'retryable'
    if (logicalRemoval(analyzed.data, submissionId, fileId)) return 'removed'
    if (analyzed.data.status === 'already_removed') return 'already_removed'
    return analyzed.data.status === 'protected' ? 'protected' : 'retryable'
  }
  if (prepared.data.status !== 'prepared') return 'retryable'
  return cleanupPrepared(actor, submissionId, fileId, prepared.data)
}

export type GuestStageCleanupResult = FileRemovalStatus | 'registered'

export async function cleanupGuestStagedUpload(
  guest: { sessionId: string; token: string },
  submissionId: string,
  objectPath: string,
  explicitCancel: boolean,
): Promise<GuestStageCleanupResult> {
  const parts = stagePath.exec(objectPath)
  if (!uuid.test(guest.sessionId) || !uuid.test(submissionId) || !parts ||
      parts[1] !== guest.sessionId || parts[2] !== submissionId) return 'unavailable'

  const admin = createAdminClient()
  let claimed
  try {
    claimed = await admin.rpc('claim_guest_unregistered_staged_upload_cleanup', {
      p_session_id: guest.sessionId, p_access_token: guest.token,
      p_submission_id: submissionId, p_object_name: objectPath,
    })
  } catch {
    return 'retryable'
  }
  if (claimed.error || !record(claimed.data)) return 'retryable'
  const data = claimed.data
  if (typeof data.file_id === 'string' && uuid.test(data.file_id) && logicalRemoval(data, submissionId, data.file_id)) return 'removed'
  if (data.status === 'protected') return 'protected'
  if (data.status === 'already_absent') return 'retryable'
  if (data.status === 'registered') {
    if (typeof data.file_id !== 'string' || !uuid.test(data.file_id)) return 'retryable'
    return explicitCancel
      ? removeCustomerDraftFile({ kind: 'guest', ...guest }, submissionId, data.file_id)
      : 'registered'
  }
  if (data.status !== 'claimed' || typeof data.file_id !== 'string' ||
      !uuid.test(data.file_id)) return 'retryable'
  return cleanupPrepared({ kind: 'guest', ...guest }, submissionId, data.file_id, data)
}
