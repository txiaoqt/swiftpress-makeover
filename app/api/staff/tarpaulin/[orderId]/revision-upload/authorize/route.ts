import { requireBranchAdmin } from '@/lib/auth/branch-admin'
import { parseTarpaulinQueue, tarpaulinUuid } from '@/lib/order/registered-customer-tarpaulin'
import { createAdminClient } from '@/lib/supabase/admin'
import {
  makeRevisionObjectPath, parseRevisionFileMetadata, parseRevisionRecordingState,
  readSmallRevisionJson, signRevisionUploadIntent,
} from '@/lib/staff/tarpaulin-revision-upload'

export const runtime = 'nodejs'

function failure(message: string, status: number) {
  return Response.json({ status: 'error', message }, { status })
}

export async function POST(request: Request, { params }: { params: Promise<{ orderId: string }> }) {
  const { orderId } = await params
  if (!tarpaulinUuid.test(orderId)) return failure('This Tarpaulin order is unavailable.', 400)
  let input: unknown
  try { input = await readSmallRevisionJson(request) } catch { return failure('Choose one valid revision file.', 400) }
  if (typeof input !== 'object' || input === null || Array.isArray(input)) return failure('Choose one valid revision file.', 400)
  const fields = input as Record<string, unknown>
  if (Object.keys(fields).sort().join(',') !== 'expected_version,file_name,mime_type,size_bytes') return failure('Choose one valid revision file.', 400)
  const file = parseRevisionFileMetadata(fields)
  const expectedVersion = fields.expected_version
  if (!file || !Number.isSafeInteger(expectedVersion) || Number(expectedVersion) < 0) {
    return failure('Choose a PDF, PNG, JPG, or JPEG revision no larger than 100 MiB.', 400)
  }
  const secret = process.env.SWIFTPRESS_TARPAULIN_UPLOAD_INTENT_SECRET?.trim()
  if (!secret || secret.length < 32) return failure('Revision uploads are temporarily unavailable.', 503)

  try {
    const { supabase } = await requireBranchAdmin()
    const claims = await supabase.auth.getClaims()
    const actorId = claims.data?.claims?.sub
    if (typeof actorId !== 'string' || !tarpaulinUuid.test(actorId)) return failure('Branch Admin session unavailable.', 401)
    const queueResult = await supabase.rpc('get_branch_tarpaulin_queue')
    const queue = queueResult.error ? null : parseTarpaulinQueue(queueResult.data)
    const order = queue?.find((item) => item.id === orderId)
    if (!order || order.status !== 'confirmed' || !order.artwork.configuration.layout_design ||
      order.artwork.approved_at || order.artwork.version !== expectedVersion) {
      return failure('The revision state changed. Refresh this order and try again.', 409)
    }

    const objectPath = makeRevisionObjectPath(orderId, file.extension)
    const admin = createAdminClient()
    const bucket = await admin.storage.getBucket('order-files')
    if (bucket.error || !bucket.data) return failure('Private upload limits could not be checked. Please retry.', 503)
    const cap = bucket.data.file_size_limit
    if (cap !== null && (!Number.isSafeInteger(cap) || Number(cap) < 1)) return failure('Private upload limits are unavailable.', 503)
    if (cap !== null && file.sizeBytes > Number(cap)) return failure(`Choose a revision no larger than ${Number(cap) / 1_048_576} MiB.`, 400)
    const stateResult = await admin.rpc('get_tarpaulin_revision_recording_state', {
      p_order_id: orderId, p_object_path: objectPath,
    })
    const state = stateResult.error ? null : parseRevisionRecordingState(stateResult.data)
    if (!state || !state.recordingEligible || state.version !== expectedVersion) {
      return failure('The revision state changed. Refresh this order and try again.', 409)
    }
    const signed = await admin.storage.from('order-files').createSignedUploadUrl(objectPath, { upsert: false })
    if (signed.error || !signed.data || signed.data.path !== objectPath) {
      return failure('The private upload could not be prepared. Please try again.', 503)
    }
    const intent = signRevisionUploadIntent({
      orderId, actorId, expectedVersion: Number(expectedVersion), objectPath,
      fileName: file.fileName, mimeType: file.mimeType, sizeBytes: file.sizeBytes,
    }, secret)
    // Recheck order state after signing and before returning the Storage token.
    const finalStateResult = await admin.rpc('get_tarpaulin_revision_recording_state', {
      p_order_id: orderId, p_object_path: objectPath,
    })
    const finalState = finalStateResult.error ? null : parseRevisionRecordingState(finalStateResult.data)
    if (!finalState) return failure('Revision upload status is temporarily unavailable. Please try again.', 503)
    if (!finalState.recordingEligible || finalState.version !== expectedVersion) {
      return failure('The revision state changed. Refresh this order and try again.', 409)
    }
    return Response.json({ status: 'ready', path: objectPath, token: signed.data.token, intent })
  } catch {
    return failure('The private upload could not be prepared. Refresh and try again.', 503)
  }
}
