import { isFileAvailable } from '../../../../lib/files/availability'
import { createHash } from 'node:crypto'

import { createAdminClient } from '../../../../lib/supabase/admin'
import { createClient } from '../../../../lib/supabase/server'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

type OriginalPhoto = {
  file_id: string
  order_id: string
  original_file_name: string
  mime_type: 'image/jpeg' | 'image/png'
  bucket: 'order-files'
  object_path: string
  sha256_hex: string
  storage_scope: 'registered' | 'walk_in_temporary'
}

const uuidPathSegment = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
const registeredObjectPath = new RegExp(`^registered/${uuidPathSegment}/${uuidPathSegment}/[1-9][0-9]*$`, 'i')
const guestObjectPath = new RegExp(`^walk-in/${uuidPathSegment}/${uuidPathSegment}/[1-9][0-9]*$`, 'i')

function parseOriginalPhoto(value: unknown): OriginalPhoto | null {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return null
  const row = value as Record<string, unknown>
  if (typeof row.file_id !== 'string' || !uuidPattern.test(row.file_id) ||
      typeof row.order_id !== 'string' || !uuidPattern.test(row.order_id) ||
      typeof row.original_file_name !== 'string' || !row.original_file_name.trim() ||
      (row.mime_type !== 'image/jpeg' && row.mime_type !== 'image/png') || row.bucket !== 'order-files' ||
      (row.storage_scope !== 'registered' && row.storage_scope !== 'walk_in_temporary') ||
      typeof row.object_path !== 'string' ||
      (row.storage_scope === 'registered' && !registeredObjectPath.test(row.object_path)) ||
      (row.storage_scope === 'walk_in_temporary' && !guestObjectPath.test(row.object_path)) ||
      typeof row.sha256_hex !== 'string' || !/^[0-9a-f]{64}$/.test(row.sha256_hex)) return null
  return row as OriginalPhoto
}

function safeDownloadName(name: string, mimeType: OriginalPhoto['mime_type']) {
  const extension = mimeType === 'image/png' ? '.png' : '.jpg'
  const base = name.replace(/\.[^.]+$/, '').replace(/[^A-Za-z0-9._ -]/g, '_').trim().slice(0, 100) || 'photo'
  return `${base}${extension}`
}

export async function GET(request: Request, { params }: { params: Promise<{ fileId: string }> }) {
  const { fileId } = await params
  const orderId = new URL(request.url).searchParams.get('orderId')
  if (!uuidPattern.test(fileId) || !orderId || !uuidPattern.test(orderId)) return new Response('Not found', { status: 404 })

  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || typeof claims?.claims?.sub !== 'string') return new Response('Not found', { status: 404 })
  const { data: authorized, error: authorizationError } = await supabase.rpc('can_access_photo_original', { p_order_id: orderId, p_file_id: fileId })
  if (authorizationError || authorized !== true) return new Response('Not found', { status: 404 })

  if (!await isFileAvailable(fileId)) return new Response('File unavailable', { status: 409, headers: { 'Cache-Control': 'private, no-store' } })

  const admin = createAdminClient()
  const { data: resolved, error: resolverError } = await admin.rpc('get_photo_original_for_secure_download', { p_order_id: orderId, p_file_id: fileId })
  const photo = resolverError ? null : parseOriginalPhoto(resolved)
  if (!photo || photo.file_id !== fileId || photo.order_id !== orderId) return new Response('Not found', { status: 404 })
  const { data: stored, error: storageError } = await admin.storage.from(photo.bucket).download(photo.object_path)
  if (storageError || !stored) return new Response('Photo unavailable', { status: 409 })
  const content = Buffer.from(await stored.arrayBuffer())
  const matchesSignature = photo.mime_type === 'image/png'
    ? content.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))
    : content.subarray(0, 3).equals(Buffer.from([255, 216, 255]))
  if (!matchesSignature || createHash('sha256').update(content).digest('hex') !== photo.sha256_hex) return new Response('Photo integrity check failed', { status: 409 })

  return new Response(content, { headers: {
    'Cache-Control': 'private, no-store, max-age=0',
    'Content-Disposition': `attachment; filename="${safeDownloadName(photo.original_file_name, photo.mime_type)}"`,
    'Content-Security-Policy': "default-src 'none'; frame-ancestors 'none'",
    'Content-Type': photo.mime_type,
    'X-Content-Type-Options': 'nosniff',
  } })
}
