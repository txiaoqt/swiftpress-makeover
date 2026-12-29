import { PortalResponse } from '@/web/edge/runtime.mjs'

import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import { createAdminClient } from '../../../../../lib/supabase/admin'
import { attachManagedUploadEndpoint } from '../../../../../lib/files/managed-upload-server'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export async function POST(request: Request) {
  const credentials = await readGuestCredentials()
  if (!credentials) return PortalResponse.json({ message: 'Walk-in session unavailable.' }, { status: 401 })
  let body: unknown
  try { body = await request.json() } catch { return PortalResponse.json({ message: 'Invalid request.' }, { status: 400 }) }
  const submissionId = typeof body === 'object' && body !== null && 'submissionId' in body ? (body as { submissionId?: unknown }).submissionId : null
  if (typeof submissionId !== 'string' || !uuidPattern.test(submissionId)) return PortalResponse.json({ message: 'Invalid order setup.' }, { status: 400 })

  const admin = createAdminClient()
  const { data: context, error } = await admin.rpc('get_guest_upload_context', {
    p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: submissionId,
  })
  if (error?.code === '28000') return PortalResponse.json({ message: 'Walk-in session expired.' }, { status: 401 })
  if (error || !context || typeof context !== 'object' || Array.isArray(context)) return PortalResponse.json({ message: 'Order setup unavailable.' }, { status: 404 })
  const value = context as Record<string, unknown>
  if (value.can_upload_more !== true || typeof value.next_storage_object_name !== 'string') return PortalResponse.json({ message: 'No upload slot is available.' }, { status: 409 })
  if (process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true') {
    const declaration = body as Record<string, unknown>
    if (typeof declaration.originalFileName !== 'string' || typeof declaration.mimeType !== 'string' ||
      !Number.isSafeInteger(declaration.sizeBytes) || Number(declaration.sizeBytes) < 1) {
      return PortalResponse.json({ message: 'Invalid upload declaration.' }, { status: 400 })
    }
    const issued = await admin.rpc('issue_guest_draft_upload', { p_session_id: credentials.sessionId,
      p_access_token: credentials.token, p_submission_id: submissionId,
      p_original_file_name: declaration.originalFileName, p_mime_type: declaration.mimeType, p_size_bytes: declaration.sizeBytes,
    }).abortSignal(AbortSignal.timeout(5_000))
    if (issued.error?.code === 'PT409' || issued.error?.code === '55P03') {
      return PortalResponse.json({ message: 'This order is being updated. Please retry shortly.' }, { status: 409 })
    }
    if (issued.error?.code === '55000') {
      return PortalResponse.json({ message: 'This upload setup has changed. Refresh before trying again.' }, { status: 409 })
    }
    const admission = issued.error ? null : attachManagedUploadEndpoint(issued.data)
    if (!admission) return PortalResponse.json({ message: 'Secure upload is temporarily unavailable.' }, { status: 503 })
    return PortalResponse.json(admission, { headers: { 'Cache-Control': 'no-store' } })
  }
  if (process.env.SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED === 'true' || value.photo_lifecycle_version === 1) {
    const admission = await admin.rpc('admit_guest_draft_write', {
      p_session_id: credentials.sessionId, p_access_token: credentials.token,
      p_submission_id: submissionId, p_object_path: value.next_storage_object_name,
    }).abortSignal(AbortSignal.timeout(5_000))
    if (admission.error?.code === 'PT409') {
      return PortalResponse.json({ message: 'This order is being updated. Please retry shortly.' }, { status: 409 })
    }
    if (admission.error?.code === '55000') {
      return PortalResponse.json({ message: 'This upload setup has changed. Refresh before trying again.' }, { status: 409 })
    }
    if (admission.error || typeof admission.data !== 'string') {
      return PortalResponse.json({ message: 'Secure upload is temporarily unavailable.' }, { status: 503 })
    }
  }
  const { data: signed, error: signedError } = await admin.storage.from('order-files').createSignedUploadUrl(value.next_storage_object_name, { upsert: false })
  if (signedError || !signed?.token) return PortalResponse.json({ message: 'Secure upload is temporarily unavailable.' }, { status: 503 })
  return PortalResponse.json({ path: value.next_storage_object_name, token: signed.token, context })
}
