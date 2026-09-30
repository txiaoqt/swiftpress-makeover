import { NextResponse } from 'next/server'

import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import { processGuestFile } from '../../../../../lib/guest/file-processing'
import { cleanupGuestStagedUpload } from '../../../../../lib/order/customer-draft-file-removal'
import { createAdminClient } from '../../../../../lib/supabase/admin'

const uuidPattern =
  '[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
const stagedPathPattern = new RegExp(
  `^walk-in\/(${uuidPattern})\/(${uuidPattern})\/([1-9][0-9]*)$`,
  'i',
)

type UploadContext = {
  submission_id: string
  next_file_sequence: number
  next_storage_object_name: string
  can_upload_more: true
}

function parseAuthoritativeUploadContext(
  value: unknown,
  submissionId: string,
  fileSequence: number,
  objectPath: string,
): UploadContext | null {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return null
  }

  const context = value as Record<string, unknown>
  if (
    context.submission_id !== submissionId ||
    context.can_upload_more !== true ||
    context.next_file_sequence !== fileSequence ||
    context.next_storage_object_name !== objectPath
  ) {
    return null
  }

  return context as UploadContext
}

export async function POST(request: Request) {
  const credentials = await readGuestCredentials()
  if (!credentials) {
    return NextResponse.json(
      { message: 'Guest session unavailable.' },
      { status: 401 },
    )
  }

  let body: unknown
  try {
    body = await request.json()
  } catch {
    return NextResponse.json({ message: 'Invalid request.' }, { status: 400 })
  }

  const value =
    typeof body === 'object' && body !== null
      ? body as Record<string, unknown>
      : {}
  if (
    typeof value.path !== 'string' ||
    typeof value.originalFileName !== 'string'
  ) {
    return NextResponse.json(
      { message: 'Invalid file registration.' },
      { status: 400 },
    )
  }

  const pathMatch = stagedPathPattern.exec(value.path)
  if (!pathMatch || pathMatch[1].toLowerCase() !== credentials.sessionId.toLowerCase()) {
    return NextResponse.json(
      { message: 'Invalid file registration.' },
      { status: 400 },
    )
  }

  const submissionId = pathMatch[2]
  const fileSequence = Number(pathMatch[3])
  if (!Number.isSafeInteger(fileSequence)) {
    return NextResponse.json(
      { message: 'Invalid file registration.' },
      { status: 400 },
    )
  }

  const admin = createAdminClient()
  const uploadContextArguments = {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_submission_id: submissionId,
  }
  const precheck = await admin.rpc(
    'get_guest_upload_context',
    uploadContextArguments,
  )
  if (precheck.error?.code === '28000') {
    return NextResponse.json(
      { message: 'Guest session expired.' },
      { status: 401 },
    )
  }
  const authorized = precheck.error
    ? null
    : parseAuthoritativeUploadContext(
        precheck.data,
        submissionId,
        fileSequence,
        value.path,
      )
  if (!authorized) {
    return NextResponse.json(
      { message: 'File registration is no longer authorized.' },
      { status: 409 },
    )
  }

  const { data, error } = await admin.rpc('register_guest_staged_file', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_object_name: authorized.next_storage_object_name,
    p_original_file_name: value.originalFileName,
  })
  if (error?.code === '28000') {
    return NextResponse.json(
      { message: 'Guest session expired.' },
      { status: 401 },
    )
  }
  if (error || typeof data !== 'string') {
    const cleanup = await cleanupGuestStagedUpload(
      credentials, submissionId, authorized.next_storage_object_name, false,
    )
    if (cleanup === 'registered') {
      return NextResponse.json({
        status: 'unavailable', retryable: true,
        message: 'File added. Refresh or retry file checking while your Guest session is active.',
      })
    }
    return NextResponse.json(
      {
        message:
          error?.code === '22023' || error?.code === '23514'
            ? 'The file does not meet this service’s rules.'
            : 'The file could not be added safely.',
      },
      { status: cleanup === 'retryable' ? 503 : 422 },
    )
  }

  try {
    const processing = await processGuestFile(
      credentials,
      authorized.submission_id,
      data,
    )
    return NextResponse.json({ fileId: data, ...processing })
  } catch {
    // Registration succeeded. Do not repeat registration or remove its bytes.
    return NextResponse.json({
      fileId: data,
      status: 'unavailable',
      retryable: true,
      message:
        'File added. Refresh or retry file checking while your Guest session is active.',
    })
  }
}
