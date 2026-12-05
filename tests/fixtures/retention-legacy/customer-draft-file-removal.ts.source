import 'server-only'
import { retainDraftFileForUnresolvedWrites } from '../files/draft-write-safety'
import { matchesDraftObject } from '../files/draft-object-identity'

import { createAdminClient } from '../supabase/admin'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
const stagePath = /^walk-in\/([0-9a-f-]{36})\/([0-9a-f-]{36})\/([1-9][0-9]*)$/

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

async function cleanupPrepared(
  actor: Actor, submissionId: string, fileId: string,
  prepared: unknown,
): Promise<FileRemovalStatus> {
  const target = identity(prepared, actor, submissionId, fileId)
  if (!target) return 'retryable'
  if (await retainDraftFileForUnresolvedWrites(submissionId, fileId,
    [target.original_object_path, target.preview_object_path])) return 'retryable'
  const admin = createAdminClient()
  const paths = [target.original_object_path]
  if (target.preview_object_path) paths.push(target.preview_object_path)
  try {
    const removed = await admin.storage.from('order-files').remove(paths)
    if (removed.error) return 'retryable'
  } catch {
    return 'retryable'
  }

  const rpc = actor.kind === 'registered'
    ? 'finalize_registered_customer_draft_file_removal'
    : 'finalize_guest_draft_file_removal'
  let finalized
  try {
    finalized = await admin.rpc(rpc, argumentsFor(actor, submissionId, fileId))
  } catch {
    return 'retryable'
  }
  if (finalized.error || !record(finalized.data)) return 'retryable'
  return finalized.data.status === 'removed' || finalized.data.status === 'already_removed'
    ? 'removed' : 'retryable'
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
  if (prepared.data.status === 'already_removed') return 'already_removed'
  if (prepared.data.status === 'protected') return 'protected'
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
  if (data.status === 'protected') return 'protected'
  if (data.status === 'already_absent') return 'already_removed'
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
