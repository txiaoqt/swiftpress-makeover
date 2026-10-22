import { isFileAvailable } from '../../../../../lib/files/availability'
import { createHash } from 'node:crypto'

import { createAdminClient } from '../../../../../lib/supabase/admin'
import { createClient } from '../../../../../lib/supabase/server'
import {
  resolveCanonicalArtifact,
  type CanonicalArtifactRow,
} from '../../../../../lib/order/canonical-artifact'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

type CanonicalRouteFailureClass =
  | 'authenticated_subject_missing'
  | 'authorization_false'
  | 'authorization_rpc_error'
  | 'claims_resolution_error'
  | 'integrity_failure'
  | 'resolver_error'
  | 'resolver_unavailable'
  | 'storage_error'

function errorCode(error: unknown) {
  if (
    typeof error === 'object' &&
    error !== null &&
    'code' in error &&
    typeof error.code === 'string'
  ) return error.code
  return undefined
}

function logCanonicalRouteFailure(
  failureClass: CanonicalRouteFailureClass,
  error?: unknown,
) {
  console.error('SwiftPress canonical route failed', {
    failureClass,
    errorCode: errorCode(error),
  })
}

export async function GET(
  _request: Request,
  { params }: { params: Promise<{ fileId: string }> },
) {
  const { fileId } = await params
  if (!uuidPattern.test(fileId)) return new Response('Not found', { status: 404 })

  const supabase = await createClient()
  const { data: claimsData, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError) {
    logCanonicalRouteFailure('claims_resolution_error', claimsError)
    return new Response('Not found', { status: 404 })
  }
  const subject = claimsData?.claims?.sub
  if (typeof subject !== 'string' || !uuidPattern.test(subject)) {
    logCanonicalRouteFailure('authenticated_subject_missing')
    return new Response('Not found', { status: 404 })
  }

  const { data: authorized, error: authorizationError } = await supabase.rpc(
    'can_view_canonical_artifact',
    { p_file_id: fileId },
  )
  if (authorizationError) {
    logCanonicalRouteFailure('authorization_rpc_error', authorizationError)
    return new Response('Not found', { status: 404 })
  }
  if (authorized !== true) {
    logCanonicalRouteFailure('authorization_false')
    return new Response('Not found', { status: 404 })
  }

  if (!await isFileAvailable(fileId)) return new Response('File unavailable', { status: 409, headers: { 'Cache-Control': 'private, no-store' } })

  const admin = createAdminClient()
  const { data, error } = await admin.rpc(
    'get_canonical_artifact_for_secure_viewer',
    { p_file_id: fileId },
  )
  if (error) {
    logCanonicalRouteFailure('resolver_error', error)
    return new Response('Not found', { status: 404 })
  }
  if (!data) {
    logCanonicalRouteFailure('resolver_unavailable')
    return new Response('Not found', { status: 404 })
  }

  const artifact = resolveCanonicalArtifact(data as CanonicalArtifactRow)
  if (!artifact) {
    logCanonicalRouteFailure('resolver_unavailable')
    return new Response('Canonical artifact unavailable', { status: 409 })
  }

  const { data: stored, error: storageError } = await admin.storage
    .from(artifact.bucket)
    .download(artifact.objectPath)
  if (storageError || !stored) {
    logCanonicalRouteFailure('storage_error', storageError)
    return new Response('Canonical artifact unavailable', { status: 409 })
  }
  const content = Buffer.from(await stored.arrayBuffer())
  const mimeType = artifact.mimeType ?? 'application/pdf'
  const matchesSignature = mimeType === 'application/pdf'
    ? content.subarray(0, 5).equals(Buffer.from('%PDF-'))
    : mimeType === 'image/png'
      ? content.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))
      : content.subarray(0, 3).equals(Buffer.from([255, 216, 255]))
  if (
    !matchesSignature ||
    createHash('sha256').update(content).digest('hex') !== artifact.sha256Hex
  ) {
    logCanonicalRouteFailure('integrity_failure')
    return new Response('Canonical artifact integrity check failed', { status: 409 })
  }

  return new Response(content, {
    headers: {
      'Cache-Control': 'private, no-store, max-age=0',
      'Content-Disposition': `inline; filename="swiftpress-print-ready-${fileId}.${mimeType === 'application/pdf' ? 'pdf' : mimeType === 'image/png' ? 'png' : 'jpg'}"`,
      'Content-Security-Policy': "default-src 'none'; frame-ancestors 'self'",
      'Content-Type': mimeType,
      'X-Content-Type-Options': 'nosniff',
    },
  })
}
