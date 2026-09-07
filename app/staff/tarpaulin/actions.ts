'use server'

import { randomUUID } from 'node:crypto'
import { revalidatePath } from 'next/cache'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { createAdminClient } from '../../../lib/supabase/admin'
import { parseTarpaulinArtwork, tarpaulinUuid } from '../../../lib/order/registered-customer-tarpaulin'

function orderId(formData: FormData) {
  const value = formData.get('order_id')
  if (typeof value !== 'string' || !tarpaulinUuid.test(value)) throw new Error('Invalid order.')
  return value
}
function claimCredential(formData: FormData, expectedOrderId: string) {
  const raw = formData.get('claim_token')
  if (typeof raw !== 'string') throw new Error('Scan the claim QR or enter the PIN.')
  const value = raw.trim()
  if (/^[0-9]{6,8}$/.test(value)) return { token: value, method: 'pin_entry' as const }
  try {
    const payload: unknown = JSON.parse(value)
    if (typeof payload === 'object' && payload && 'order_id' in payload && payload.order_id === expectedOrderId &&
      'token' in payload && typeof payload.token === 'string' && /^[0-9]{6,8}$/.test(payload.token)) return { token: payload.token, method: 'qr_scan' as const }
  } catch { /* Fail closed below. */ }
  throw new Error('The claim QR or PIN is invalid for this order.')
}
export async function uploadTarpaulinRevisionAction(formData: FormData) {
  const id = orderId(formData)
  const expectedVersion = Number(formData.get('expected_version'))
  const file = formData.get('revision')
  if (!Number.isSafeInteger(expectedVersion) || expectedVersion < 0 || !(file instanceof File) || file.size < 1 || file.size > 104_857_600) {
    throw new Error('Choose a PDF, PNG, JPG, or JPEG revision up to 100 MiB.')
  }
  const leaf = file.name.normalize('NFKC').split(/[\\/]/).at(-1)?.replace(/[\u0000-\u001f\u007f]/g, '').trim() ?? ''
  const ext = leaf.split('.').at(-1)?.toLowerCase()
  const expectedMime = ext === 'pdf' ? 'application/pdf' : ext === 'png' ? 'image/png' : ['jpg', 'jpeg'].includes(ext ?? '') ? 'image/jpeg' : null
  if (!leaf || !expectedMime || file.type !== expectedMime) throw new Error('The revision format does not match PDF, PNG, JPG, or JPEG.')
  const { supabase } = await requireBranchAdmin()
  const claims = await supabase.auth.getClaims()
  const uploadedBy = claims.data?.claims?.sub
  if (typeof uploadedBy !== 'string' || !tarpaulinUuid.test(uploadedBy)) throw new Error('Branch Admin session unavailable.')
  const artworkResult = await supabase.rpc('get_tarpaulin_order_artwork', { p_order_id: id })
  const artwork = artworkResult.error ? null : parseTarpaulinArtwork(artworkResult.data)
  if (!artwork || artwork.version !== expectedVersion || artwork.approved_at) throw new Error('The revision state changed. Refresh before uploading.')
  const objectPath = `tarpaulin-revisions/${id}/${randomUUID()}.${ext === 'jpeg' ? 'jpg' : ext}`
  const admin = createAdminClient()
  const upload = await admin.storage.from('order-files').upload(objectPath, file, { contentType: expectedMime, upsert: false })
  if (upload.error) throw new Error('The private revision upload failed. Please try again.')
  let accepted = false
  try {
    const baseUrl = process.env.SWIFTPRESS_FILE_VALIDATOR_URL?.trim()
    const secret = process.env.SWIFTPRESS_VALIDATOR_SHARED_SECRET?.trim()
    if (!baseUrl || !secret) throw new Error('Validator unavailable')
    const response = await fetch(`${baseUrl.replace(/\/+$/, '')}/v1/validate-tarpaulin-revision`, {
      method: 'POST', cache: 'no-store', signal: AbortSignal.timeout(90_000),
      headers: { Authorization: `Bearer ${secret}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ order_id: id, uploaded_by: uploadedBy, expected_version: expectedVersion,
        file_name: leaf.slice(0, 255), object_path: objectPath, mime_type: expectedMime, size_bytes: file.size }),
    })
    const body: unknown = await response.json()
    accepted = response.ok && typeof body === 'object' && body !== null && 'status' in body && body.status === 'valid'
    if (!accepted) throw new Error('The revision was not accepted. It must be readable and contain exactly one design or PDF page.')
  } finally {
    if (!accepted) await admin.storage.from('order-files').remove([objectPath])
  }
  revalidatePath('/staff/tarpaulin')
  revalidatePath(`/orders/${id}`)
}
export async function startTarpaulinOrderAction(formData: FormData) {
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('start_next_tarpaulin_order', { p_order_id: orderId(formData) })
  if (error) throw new Error('The order cannot start. Verify approval, next-eligible position, branch, and inventory.')
  revalidatePath('/staff/tarpaulin')
}
export async function markTarpaulinReadyAction(formData: FormData) {
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('mark_tarpaulin_order_ready', { p_order_id: orderId(formData) })
  if (error) throw new Error('The order could not be marked Ready for Claiming.')
  revalidatePath('/staff/tarpaulin')
}
export async function releaseTarpaulinOrderAction(formData: FormData) {
  const id = orderId(formData); const credential = claimCredential(formData, id)
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('release_tarpaulin_order', { p_order_id: id, p_token: credential.token, p_verification_method: credential.method })
  if (error) throw new Error('Release failed. Check the PIN, branch, payment, artwork, status, and inventory.')
  revalidatePath('/staff/tarpaulin')
}
