import 'server-only'
import { retainDraftFileForUnresolvedWrites } from '../files/draft-write-safety'
import { matchesDraftObject } from '../files/draft-object-identity'

import { createAdminClient } from '../supabase/admin'

type CleanupClaim = {
  file_id: string
  cleanup_claim_id: string
  guest_session_id: string
  submission_id: string
  file_sequence: number
  original_bucket: string
  original_object_path: string
  preview_bucket: string | null
  preview_object_path: string | null
}

export type GuestCleanupResult = {
  claimed: number
  finalized: number
  retryable: number
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function parseClaim(value: unknown): CleanupClaim | null {
  if (!isRecord(value)) return null
  const fileId = String(value.file_id ?? '')
  const claimId = String(value.cleanup_claim_id ?? '')
  const sessionId = String(value.guest_session_id ?? '')
  const submissionId = String(value.submission_id ?? '')
  if (![fileId, claimId, sessionId, submissionId].every((item) => uuid.test(item))) return null

  const originalBucket = value.original_bucket
  const originalPath = value.original_object_path
  const previewBucket = value.preview_bucket
  const previewPath = value.preview_object_path
  const fileSequence = Number(value.file_sequence)
  if (!Number.isInteger(fileSequence) || fileSequence < 1) return null
  if (originalBucket !== 'order-files') return null
  if (!matchesDraftObject(originalPath, `walk-in/${sessionId}/${submissionId}/${fileSequence}`)) return null
  if ((previewBucket === null) !== (previewPath === null)) return null
  if (
    previewBucket !== null &&
    (previewBucket !== 'order-files' ||
      !matchesDraftObject(previewPath, `validation-previews/registered/${submissionId}/${fileId}.pdf`))
  ) return null

  return {
    file_id: fileId,
    cleanup_claim_id: claimId,
    guest_session_id: sessionId,
    submission_id: submissionId,
    file_sequence: fileSequence,
    original_bucket: originalBucket,
    original_object_path: originalPath,
    preview_bucket: previewBucket as string | null,
    preview_object_path: previewPath as string | null,
  }
}

async function release(fileId: string, claimId: string) {
  const admin = createAdminClient()
  await admin.rpc('release_guest_abandoned_file_cleanup', {
    p_file_id: fileId,
    p_cleanup_claim_id: claimId,
  })
}

async function releaseCustomerRemoval(fileId: string, claimId: string) {
  const admin = createAdminClient()
  await admin.rpc('release_guest_customer_removed_file_cleanup', {
    p_file_id: fileId,
    p_cleanup_claim_id: claimId,
  })
}

export async function cleanupGuestAbandonedResources(limit = 25): Promise<GuestCleanupResult> {
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) {
    throw new Error('Guest cleanup batch size is invalid.')
  }

  const admin = createAdminClient()
  const claimed = await admin.rpc('claim_guest_abandoned_file_cleanup', { p_limit: limit })
  if (claimed.error || !Array.isArray(claimed.data)) {
    throw new Error('Guest cleanup claims are unavailable.')
  }

  let finalized = 0
  let retryable = 0
  for (const rawClaim of claimed.data) {
    const claim = parseClaim(rawClaim)
    if (!claim) {
      retryable += 1
      if (isRecord(rawClaim) && uuid.test(String(rawClaim.file_id ?? '')) && uuid.test(String(rawClaim.cleanup_claim_id ?? ''))) {
        await release(String(rawClaim.file_id), String(rawClaim.cleanup_claim_id))
      }
      continue
    }

    if (await retainDraftFileForUnresolvedWrites(claim.submission_id, claim.file_id,
      [claim.original_object_path, claim.preview_object_path])) {
      retryable += 1
      await release(claim.file_id, claim.cleanup_claim_id)
      continue
    }
    const objects = [{ bucket: claim.original_bucket, path: claim.original_object_path }]
    if (claim.preview_bucket && claim.preview_object_path) {
      objects.push({ bucket: claim.preview_bucket, path: claim.preview_object_path })
    }

    let storageFailed = false
    for (const object of objects) {
      const removed = await admin.storage.from(object.bucket).remove([object.path])
      if (removed.error) {
        storageFailed = true
        break
      }
    }

    if (storageFailed) {
      retryable += 1
      await release(claim.file_id, claim.cleanup_claim_id)
      continue
    }

    const result = await admin.rpc('finalize_guest_abandoned_file_cleanup', {
      p_file_id: claim.file_id,
      p_cleanup_claim_id: claim.cleanup_claim_id,
    })
    if (result.error || result.data !== true) {
      retryable += 1
      continue
    }
    finalized += 1
  }

  const pending = await admin.rpc('claim_guest_customer_removed_file_cleanup', { p_limit: limit })
  if (pending.error || !Array.isArray(pending.data)) {
    throw new Error('Guest customer removal cleanup claims are unavailable.')
  }

  for (const rawClaim of pending.data) {
    const claim = parseClaim(rawClaim)
    if (!claim) {
      retryable += 1
      if (isRecord(rawClaim) && uuid.test(String(rawClaim.file_id ?? '')) && uuid.test(String(rawClaim.cleanup_claim_id ?? ''))) {
        await releaseCustomerRemoval(String(rawClaim.file_id), String(rawClaim.cleanup_claim_id))
      }
      continue
    }

    if (await retainDraftFileForUnresolvedWrites(claim.submission_id, claim.file_id,
      [claim.original_object_path, claim.preview_object_path])) {
      retryable += 1
      await releaseCustomerRemoval(claim.file_id, claim.cleanup_claim_id)
      continue
    }
    const objects = [{ bucket: claim.original_bucket, path: claim.original_object_path }]
    if (claim.preview_bucket && claim.preview_object_path) {
      objects.push({ bucket: claim.preview_bucket, path: claim.preview_object_path })
    }
    let storageFailed = false
    for (const object of objects) {
      const removed = await admin.storage.from(object.bucket).remove([object.path])
      if (removed.error) {
        storageFailed = true
        break
      }
    }
    if (storageFailed) {
      retryable += 1
      await releaseCustomerRemoval(claim.file_id, claim.cleanup_claim_id)
      continue
    }
    const result = await admin.rpc('finalize_guest_customer_removed_file_cleanup', {
      p_file_id: claim.file_id,
      p_cleanup_claim_id: claim.cleanup_claim_id,
    })
    if (result.error || result.data !== true) {
      retryable += 1
      continue
    }
    finalized += 1
  }

  return { claimed: claimed.data.length + pending.data.length, finalized, retryable }
}
