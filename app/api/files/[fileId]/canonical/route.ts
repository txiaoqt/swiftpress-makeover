import { createHash } from 'node:crypto'

import { createAdminClient } from '../../../../../lib/supabase/admin'
import { createClient } from '../../../../../lib/supabase/server'
import {
  resolveCanonicalArtifact,
  type CanonicalArtifactRow,
} from '../../../../../lib/order/canonical-artifact'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export async function GET(
  _request: Request,
  { params }: { params: Promise<{ fileId: string }> },
) {
  const { fileId } = await params
  if (!uuidPattern.test(fileId)) return new Response('Not found', { status: 404 })

  const supabase = await createClient()
  const { data: authorized, error: authorizationError } = await supabase.rpc(
    'can_view_canonical_artifact',
    { p_file_id: fileId },
  )
  if (authorizationError || authorized !== true) {
    return new Response('Not found', { status: 404 })
  }

  const admin = createAdminClient()
  const { data, error } = await admin.rpc(
    'get_canonical_artifact_for_secure_viewer',
    { p_file_id: fileId },
  )
  if (error || !data) return new Response('Not found', { status: 404 })

  const artifact = resolveCanonicalArtifact(data as CanonicalArtifactRow)
  if (!artifact) return new Response('Canonical artifact unavailable', { status: 409 })

  const { data: stored, error: storageError } = await admin.storage
    .from(artifact.bucket)
    .download(artifact.objectPath)
  if (storageError || !stored) return new Response('Canonical artifact unavailable', { status: 409 })
  const content = Buffer.from(await stored.arrayBuffer())
  if (
    !content.subarray(0, 5).equals(Buffer.from('%PDF-')) ||
    createHash('sha256').update(content).digest('hex') !== artifact.sha256Hex
  ) return new Response('Canonical artifact integrity check failed', { status: 409 })

  return new Response(content, {
    headers: {
      'Cache-Control': 'private, no-store, max-age=0',
      'Content-Disposition': `inline; filename="swiftpress-print-ready-${fileId}.pdf"`,
      'Content-Security-Policy': "default-src 'none'; frame-ancestors 'self'",
      'Content-Type': 'application/pdf',
      'X-Content-Type-Options': 'nosniff',
    },
  })
}
