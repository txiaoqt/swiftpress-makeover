import { PortalResponse } from '@/web/edge/runtime.mjs'
import { createClient } from '../../../../lib/supabase/server'
import { attachManagedUploadEndpoint } from '../../../../lib/files/managed-upload-server'
import { reportRpcFailure } from '../../../../lib/backend/rpc-failure'

export async function POST(request: Request) {
  if (process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED !== 'true') return new PortalResponse(null, { status: 404 })
  if (request.headers.get('origin') !== new URL(request.url).origin) return new PortalResponse(null, { status: 403 })
  let body: Record<string, unknown>
  try {
    const reader = request.body?.getReader()
    if (!reader) throw new Error('Missing body')
    const chunks: Uint8Array[] = []
    let bytes = 0
    try {
      for (;;) {
        const part = await reader.read()
        if (part.done) break
        bytes += part.value.byteLength
        if (bytes > 4096) throw new Error('Authorization body exceeds bound')
        chunks.push(part.value)
      }
    } finally { await reader.cancel() }
    const data = JSON.parse(Buffer.concat(chunks).toString('utf8'))
    if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('Invalid body')
    body = data
    if (typeof body.submissionId !== 'string' || typeof body.originalFileName !== 'string' ||
      typeof body.mimeType !== 'string' || !Number.isSafeInteger(body.sizeBytes) || Number(body.sizeBytes) < 1) throw new Error('Invalid declaration')
  } catch { return PortalResponse.json({ message: 'Invalid upload declaration.' }, { status: 400 }) }
  const supabase = await createClient()
  const result = await supabase.rpc('issue_registered_draft_upload', {
    p_submission_id: body.submissionId, p_original_file_name: body.originalFileName,
    p_mime_type: body.mimeType, p_size_bytes: body.sizeBytes,
  }).abortSignal(AbortSignal.timeout(5_000))
  if (result.error) reportRpcFailure('issue_registered_draft_upload', result.error, result.status)
  const admission = result.error ? null : attachManagedUploadEndpoint(result.data)
  if (!admission) return PortalResponse.json({ message: 'Secure upload unavailable.' }, { status: 503 })
  return PortalResponse.json(admission, { headers: { 'Cache-Control': 'no-store' } })
}
