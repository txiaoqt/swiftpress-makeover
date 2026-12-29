import { PortalResponse } from '@/web/edge/runtime.mjs'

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
    (context.photo_lifecycle_version !== 1 && (
      context.next_file_sequence !== fileSequence ||
      context.next_storage_object_name !== objectPath))
  ) {
    return null
  }

  // A Photo path was reserved before Storage upload. The protected registration
  // revalidates that exact, unbound attempt; the next context generation has advanced.
  return { ...context, next_file_sequence: fileSequence, next_storage_object_name: objectPath } as UploadContext
}

export async function POST(request: Request) {
  const credentials = await readGuestCredentials()
  if (!credentials) {
    return PortalResponse.json(
      { message: 'Walk-in session unavailable.' },
      { status: 401 },
    )
  }

  let body: unknown
  try {
    body = await request.json()
  } catch {
    return PortalResponse.json({ message: 'Invalid request.' }, { status: 400 })
  }

  const value =
    typeof body === 'object' && body !== null
      ? body as Record<string, unknown>
      : {}
  if ('cancelAttemptId' in value) {
    if (process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED !== 'true' || typeof value.cancelAttemptId !== 'string' ||
      !new RegExp(`^${uuidPattern}$`, 'i').test(value.cancelAttemptId)) return PortalResponse.json({ message: 'Invalid cancellation.' }, { status: 400 })
    const result = await createAdminClient().rpc('cancel_managed_guest_upload', {
      p_session_id: credentials.sessionId, p_access_token: credentials.token, p_attempt_id: value.cancelAttemptId,
    }).abortSignal(AbortSignal.timeout(5_000))
    return PortalResponse.json({ canceled: !result.error && result.data === true }, {
      status: result.error ? 503 : 200, headers: { 'Cache-Control': 'no-store' },
    })
  }
  if ('attemptId' in value || value.recover === true) {
    if (process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED !== 'true' ||
      (value.recover === true
        ? typeof value.submissionId !== 'string' || !new RegExp(`^${uuidPattern}$`, 'i').test(value.submissionId)
        : typeof value.attemptId !== 'string' || !new RegExp(`^${uuidPattern}$`, 'i').test(value.attemptId))) {
      return PortalResponse.json({ message: 'Managed registration unavailable.' }, { status: 409 })
    }
    const admin = createAdminClient()
    const registered = await admin.rpc(value.recover === true ? 'recover_managed_guest_draft_upload' : 'register_managed_guest_draft_file', {
      p_session_id: credentials.sessionId, p_access_token: credentials.token,
      ...(value.recover === true ? { p_submission_id: value.submissionId } : { p_attempt_id: value.attemptId }),
    }).abortSignal(AbortSignal.timeout(5_000))
    const data = registered.data as { file_id?: unknown; submission_id?: unknown } | null
    if (!registered.error && value.recover === true && data?.file_id === null) return PortalResponse.json({ recovered: false }, { headers: { 'Cache-Control': 'no-store' } })
    if (registered.error || !data || typeof data.file_id !== 'string' || typeof data.submission_id !== 'string') {
      return PortalResponse.json({ message: 'File status could not be confirmed. Refresh before trying again.' }, { status: 503 })
    }
    try {
      const processing = await processGuestFile(credentials, data.submission_id, data.file_id)
      return PortalResponse.json({ fileId: data.file_id, ...processing }, { headers: { 'Cache-Control': 'no-store' } })
    } catch {
      return PortalResponse.json({ fileId: data.file_id, status: 'unavailable', retryable: true,
        message: 'File added. Refresh or retry file checking while your Walk-in session is active.' })
    }
  }
  // A legacy signed capability may still dispatch Storage bytes. Reject its
  // adoption here; the database independently fences older deployments/RPCs.
  if (process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true') {
    return PortalResponse.json({ message: 'Managed upload registration required.' }, {
      status: 409, headers: { 'Cache-Control': 'no-store' },
    })
  }
  if (
    typeof value.path !== 'string' ||
    typeof value.originalFileName !== 'string'
  ) {
    return PortalResponse.json(
      { message: 'Invalid file registration.' },
      { status: 400 },
    )
  }

  const pathMatch = stagedPathPattern.exec(value.path)
  if (!pathMatch || pathMatch[1].toLowerCase() !== credentials.sessionId.toLowerCase()) {
    return PortalResponse.json(
      { message: 'Invalid file registration.' },
      { status: 400 },
    )
  }

  const submissionId = pathMatch[2]
  const fileSequence = Number(pathMatch[3])
  if (!Number.isSafeInteger(fileSequence)) {
    return PortalResponse.json(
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
    return PortalResponse.json(
      { message: 'Walk-in session expired.' },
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
    return PortalResponse.json(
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
    return PortalResponse.json(
      { message: 'Walk-in session expired.' },
      { status: 401 },
    )
  }
  if (error || typeof data !== 'string') {
    const cleanup = await cleanupGuestStagedUpload(
      credentials, submissionId, authorized.next_storage_object_name, false,
    )
    if (cleanup === 'registered') {
      return PortalResponse.json({
        status: 'unavailable', retryable: true,
        message: 'File added. Refresh or retry file checking while your Walk-in session is active.',
      })
    }
    return PortalResponse.json(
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
    return PortalResponse.json({ fileId: data, ...processing })
  } catch {
    // Registration succeeded. Do not repeat registration or remove its bytes.
    return PortalResponse.json({
      fileId: data,
      status: 'unavailable',
      retryable: true,
      message:
        'File added. Refresh or retry file checking while your Walk-in session is active.',
    })
  }
}
