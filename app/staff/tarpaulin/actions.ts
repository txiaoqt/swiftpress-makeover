'use server'

import { randomUUID } from 'node:crypto'
import { revalidatePath } from 'next/cache'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { createAdminClient } from '../../../lib/supabase/admin'
import { parseTarpaulinArtwork, parseTarpaulinQueue, tarpaulinUuid } from '../../../lib/order/registered-customer-tarpaulin'

type ActionState = { status: 'idle' | 'success' | 'error'; message: string }

function orderId(formData: FormData) {
  const value = formData.get('order_id')
  if (typeof value !== 'string' || !tarpaulinUuid.test(value)) throw new Error('Invalid order.')
  return value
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
  revalidatePath(`/staff/tarpaulin/${id}`)
  revalidatePath(`/orders/${id}`)
}
export async function startTarpaulinOrderAction(_state: ActionState, formData: FormData): Promise<ActionState> {
  const value = formData.get('order_id')
  if (typeof value !== 'string' || !tarpaulinUuid.test(value)) {
    return { status: 'error', message: 'The selected Tarpaulin order is invalid.' }
  }
  const id = value
  const { supabase } = await requireBranchAdmin()
  const queueResult = await supabase.rpc('get_branch_tarpaulin_queue')
  const queue = queueResult.error ? null : parseTarpaulinQueue(queueResult.data)
  const order = queue?.find((item) => item.id === id)
  if (!order) return { status: 'error', message: 'This order is no longer eligible to start. Refresh the queue and try again.' }
  if (!order.artwork.approved_at || !order.artwork.production_ready) {
    return { status: 'error', message: 'This artwork must be approved before production can start.' }
  }
  if (order.inventory.some((item) => !item.sufficient)) {
    return { status: 'error', message: 'Required materials are insufficient. Check Inventory.' }
  }
  const { error } = await supabase.rpc('start_next_tarpaulin_order', { p_order_id: id })
  if (error) {
    if (error.message.includes('Tarpaulin lane already has a Processing order')) {
      return { status: 'error', message: 'Another Tarpaulin order is already in production. Mark it Ready before starting the next order.' }
    }
    if (error.message.includes('Only the next eligible Tarpaulin order may start Processing')) {
      return { status: 'error', message: 'This order is not next in the Tarpaulin production queue.' }
    }
    if (error.code === '23514' || error.message.includes('Insufficient inventory')) {
      return { status: 'error', message: 'Required materials are insufficient. Check Inventory.' }
    }
    return { status: 'error', message: 'This order is no longer eligible to start. Refresh the queue and try again.' }
  }
  revalidatePath('/staff/tarpaulin')
  revalidatePath(`/staff/tarpaulin/${id}`)
  return { status: 'success', message: 'Tarpaulin production started.' }
}
export async function markTarpaulinReadyAction(_state: ActionState, formData: FormData): Promise<ActionState> {
  const value = formData.get('order_id')
  if (typeof value !== 'string' || !tarpaulinUuid.test(value)) {
    return { status: 'error', message: 'The selected Tarpaulin order is invalid.' }
  }
  const id = value
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('mark_tarpaulin_order_ready', { p_order_id: id })
  if (error) return { status: 'error', message: 'The order could not be marked Ready for Claiming. Refresh and try again.' }
  revalidatePath('/staff/tarpaulin')
  revalidatePath(`/staff/tarpaulin/${id}`)
  return { status: 'success', message: 'Order marked Ready for Claiming.' }
}
