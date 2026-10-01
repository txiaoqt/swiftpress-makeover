import { revalidatePath } from 'next/cache'

import { requireBranchAdmin } from '@/lib/auth/branch-admin'
import { parseTarpaulinQueue, tarpaulinUuid } from '@/lib/order/registered-customer-tarpaulin'
import { createAdminClient } from '@/lib/supabase/admin'
import {
  parseRevisionRecordingState, readSmallRevisionJson, safeRevisionValidationMessage,
  verifyRevisionUploadIntent,
} from '@/lib/staff/tarpaulin-revision-upload'

export const runtime = 'nodejs'

function result(status: 'error' | 'retryable', message: string, code: number) {
  return Response.json({ status, message }, { status: code })
}

function success(orderId: string) {
  revalidatePath('/staff/tarpaulin')
  revalidatePath(`/staff/tarpaulin/${orderId}`)
  revalidatePath(`/orders/${orderId}`)
  return Response.json({ status: 'success' })
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export async function POST(request: Request, { params }: { params: Promise<{ orderId: string }> }) {
  const { orderId } = await params
  if (!tarpaulinUuid.test(orderId)) return result('error', 'This Tarpaulin order is unavailable.', 400)
  let input: unknown
  try { input = await readSmallRevisionJson(request) } catch { return result('error', 'The revision request is invalid.', 400) }
  if (!isRecord(input) || Object.keys(input).join(',') !== 'intent') return result('error', 'The revision request is invalid.', 400)
  const secret = process.env.SWIFTPRESS_TARPAULIN_UPLOAD_INTENT_SECRET?.trim()
  if (!secret || secret.length < 32) return result('retryable', 'Revision validation is temporarily unavailable. Please try again.', 503)
  const intent = verifyRevisionUploadIntent(input.intent, secret)
  if (!intent || intent.orderId !== orderId) return result('error', 'The upload authorization expired or changed. Select the file and try again.', 409)

  try {
    const { supabase } = await requireBranchAdmin()
    const claims = await supabase.auth.getClaims()
    const actorId = claims.data?.claims?.sub
    if (actorId !== intent.actorId) return result('error', 'The upload authorization does not match this Branch Admin.', 403)
    const queueResult = await supabase.rpc('get_branch_tarpaulin_queue')
    const queue = queueResult.error ? null : parseTarpaulinQueue(queueResult.data)
    const order = queue?.find((item) => item.id === orderId)
    if (!order) return result('error', 'This Tarpaulin order is unavailable to this branch.', 404)

    const admin = createAdminClient()
    async function recordingState() {
      const response = await admin.rpc('get_tarpaulin_revision_recording_state', {
        p_order_id: orderId, p_object_path: intent!.objectPath,
      })
      return response.error ? null : parseRevisionRecordingState(response.data)
    }
    async function cleanupIfSafe(validationWasInvalid: boolean) {
      const state = await recordingState()
      if (state && !state.isCanonical &&
        (state.version > intent!.expectedVersion || (validationWasInvalid && state.version === intent!.expectedVersion))) {
        await admin.storage.from('order-files').remove([intent!.objectPath])
      }
    }
    const state = await recordingState()
    if (!state) return result('retryable', 'Revision state is temporarily unavailable. Please try again.', 503)
    if (state.isCanonical && state.version === intent.expectedVersion + 1) return success(orderId)
    if (!state.recordingEligible || state.version !== intent.expectedVersion ||
      order.status !== 'confirmed' || !order.artwork.configuration.layout_design ||
      order.artwork.approved_at || order.artwork.version !== intent.expectedVersion) {
      await cleanupIfSafe(false)
      return result('error', 'The revision state changed. Refresh this order before uploading again.', 409)
    }

    const baseUrl = process.env.SWIFTPRESS_FILE_VALIDATOR_URL?.trim()
    const validatorSecret = process.env.SWIFTPRESS_VALIDATOR_SHARED_SECRET?.trim()
    if (!baseUrl || !validatorSecret) return result('retryable', 'Revision validation is temporarily unavailable. Please try again.', 503)
    let validatorResponse: Response
    let body: unknown
    try {
      validatorResponse = await fetch(`${baseUrl.replace(/\/+$/, '')}/v1/validate-tarpaulin-revision`, {
        method: 'POST', cache: 'no-store', signal: AbortSignal.timeout(90_000),
        headers: { Authorization: `Bearer ${validatorSecret}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ order_id: intent.orderId, uploaded_by: intent.actorId,
          expected_version: intent.expectedVersion, file_name: intent.fileName,
          object_path: intent.objectPath, mime_type: intent.mimeType, size_bytes: intent.sizeBytes }),
      })
      body = await validatorResponse.json()
    } catch {
      const latest = await recordingState()
      if (latest?.isCanonical && latest.version === intent.expectedVersion + 1) return success(orderId)
      return result('retryable', 'Revision validation is still pending. Please try again.', 503)
    }
    if (!validatorResponse.ok || !isRecord(body) || body.order_id !== orderId) {
      const latest = await recordingState()
      if (latest?.isCanonical && latest.version === intent.expectedVersion + 1) return success(orderId)
      return result('retryable', 'Revision validation is still pending. Please try again.', 503)
    }
    if (body.status === 'valid') {
      const latest = await recordingState()
      if (body.version === intent.expectedVersion + 1 && latest?.isCanonical && latest.version === body.version) return success(orderId)
      return result('retryable', 'Revision recording is still being confirmed. Please try again.', 503)
    }
    if (body.status === 'invalid') {
      const latest = await recordingState()
      if (latest?.isCanonical && latest.version === intent.expectedVersion + 1) return success(orderId)
      await cleanupIfSafe(true)
      return result('error', safeRevisionValidationMessage(body.message), 422)
    }
    return result('retryable', 'Revision validation is still pending. Please try again.', 503)
  } catch {
    return result('retryable', 'Revision validation is temporarily unavailable. Please try again.', 503)
  }
}
