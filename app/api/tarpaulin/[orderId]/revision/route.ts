import { isFileAvailable } from '../../../../../lib/files/availability'
import { createHash } from 'node:crypto'
import { createAdminClient } from '../../../../../lib/supabase/admin'
import { createClient } from '../../../../../lib/supabase/server'
import { parseTarpaulinArtwork, tarpaulinSha, tarpaulinUuid } from '../../../../../lib/order/registered-customer-tarpaulin'

export async function GET(request: Request, { params }: { params: Promise<{ orderId: string }> }) {
  const { orderId } = await params
  const url = new URL(request.url); const version = Number(url.searchParams.get('version')); const sha = url.searchParams.get('sha')
  if (!tarpaulinUuid.test(orderId) || !Number.isSafeInteger(version) || version < 1 || !sha || !tarpaulinSha.test(sha)) return new Response('Not found', { status: 404 })
  const supabase = await createClient(); const claims = await supabase.auth.getClaims()
  if (typeof claims.data?.claims?.sub !== 'string') return new Response('Not found', { status: 404 })
  const access = await supabase.rpc('get_tarpaulin_order_artwork', { p_order_id: orderId })
  const artwork = access.error ? null : parseTarpaulinArtwork(access.data)
  if (!artwork || artwork.version !== version || artwork.revision_sha256_hex !== sha) return new Response('Not found', { status: 404 })
  if (!await isFileAvailable(artwork.file_id)) return new Response('File unavailable', { status: 409, headers: { 'Cache-Control': 'private, no-store' } })

  const admin = createAdminClient()
  const resolved = await admin.rpc('get_tarpaulin_revision_for_secure_viewer', { p_order_id: orderId, p_expected_version: version, p_expected_sha256_hex: sha })
  if (resolved.error || typeof resolved.data !== 'object' || !resolved.data) return new Response('Not found', { status: 404 })
  const row = resolved.data as Record<string, unknown>
  if (row.bucket !== 'order-files' || typeof row.object_path !== 'string' || typeof row.mime_type !== 'string' || row.sha256_hex !== sha) return new Response('Not found', { status: 404 })
  const stored = await admin.storage.from(row.bucket).download(row.object_path)
  if (stored.error || !stored.data) return new Response('Artwork unavailable', { status: 409 })
  const content = Buffer.from(await stored.data.arrayBuffer())
  const signature = row.mime_type === 'application/pdf' ? content.subarray(0, 5).equals(Buffer.from('%PDF-')) :
    row.mime_type === 'image/png' ? content.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])) :
      row.mime_type === 'image/jpeg' && content.subarray(0, 3).equals(Buffer.from([255, 216, 255]))
  if (!signature || createHash('sha256').update(content).digest('hex') !== sha) return new Response('Artwork integrity check failed', { status: 409 })
  return new Response(content, { headers: { 'Cache-Control': 'private, no-store, max-age=0', 'Content-Disposition': 'inline',
    'Content-Security-Policy': "default-src 'none'; frame-ancestors 'self'", 'Content-Type': row.mime_type, 'X-Content-Type-Options': 'nosniff' } })
}
