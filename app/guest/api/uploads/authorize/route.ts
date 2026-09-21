import { NextResponse } from 'next/server'

import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import { createAdminClient } from '../../../../../lib/supabase/admin'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export async function POST(request: Request) {
  const credentials = await readGuestCredentials()
  if (!credentials) return NextResponse.json({ message: 'Guest session unavailable.' }, { status: 401 })
  let body: unknown
  try { body = await request.json() } catch { return NextResponse.json({ message: 'Invalid request.' }, { status: 400 }) }
  const submissionId = typeof body === 'object' && body !== null && 'submissionId' in body ? (body as { submissionId?: unknown }).submissionId : null
  if (typeof submissionId !== 'string' || !uuidPattern.test(submissionId)) return NextResponse.json({ message: 'Invalid order setup.' }, { status: 400 })

  const admin = createAdminClient()
  const { data: context, error } = await admin.rpc('get_guest_upload_context', {
    p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: submissionId,
  })
  if (error?.code === '28000') return NextResponse.json({ message: 'Guest session expired.' }, { status: 401 })
  if (error || !context || typeof context !== 'object' || Array.isArray(context)) return NextResponse.json({ message: 'Order setup unavailable.' }, { status: 404 })
  const value = context as Record<string, unknown>
  if (value.can_upload_more !== true || typeof value.next_storage_object_name !== 'string') return NextResponse.json({ message: 'No upload slot is available.' }, { status: 409 })
  const { data: signed, error: signedError } = await admin.storage.from('order-files').createSignedUploadUrl(value.next_storage_object_name, { upsert: false })
  if (signedError || !signed?.token) return NextResponse.json({ message: 'Secure upload is temporarily unavailable.' }, { status: 503 })
  return NextResponse.json({ path: value.next_storage_object_name, token: signed.token, context })
}
