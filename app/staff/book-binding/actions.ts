'use server'

import { revalidatePath } from 'next/cache'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function orderId(formData: FormData) {
  const value = formData.get('order_id')
  if (typeof value !== 'string' || !uuidPattern.test(value)) throw new Error('Invalid order.')
  return value
}

function claimCredential(formData: FormData, expectedOrderId: string) {
  const value = formData.get('claim_token')
  if (typeof value !== 'string') throw new Error('Scan the claim QR or enter the 6–8 digit PIN.')
  const normalized = value.trim()
  if (/^[0-9]{6,8}$/.test(normalized)) {
    return { token: normalized, method: 'pin_entry' as const }
  }

  try {
    const payload: unknown = JSON.parse(normalized)
    if (
      typeof payload === 'object' && payload !== null &&
      'order_id' in payload && payload.order_id === expectedOrderId &&
      'token' in payload && typeof payload.token === 'string' &&
      /^[0-9]{6,8}$/.test(payload.token)
    ) {
      return { token: payload.token, method: 'qr_scan' as const }
    }
  } catch {
    // Fall through to the same fail-closed validation message.
  }

  throw new Error('The claim QR or PIN is invalid for this order.')
}

export async function startBookBindingOrderAction(formData: FormData) {
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('start_next_book_binding_order', { p_order_id: orderId(formData) })
  if (error) throw new Error('The order could not be started. Verify it is next in the Standard queue.')
  revalidatePath('/staff/book-binding')
}

export async function markBookBindingReadyAction(formData: FormData) {
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('mark_book_binding_order_ready', { p_order_id: orderId(formData) })
  if (error) throw new Error('The order could not be marked ready.')
  revalidatePath('/staff/book-binding')
}

export async function releaseBookBindingOrderAction(formData: FormData) {
  const id = orderId(formData)
  const credential = claimCredential(formData, id)
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('release_book_binding_order', {
    p_order_id: id,
    p_token: credential.token,
    p_verification_method: credential.method,
  })
  if (error) throw new Error('Release failed. Check the PIN, branch, payment, status, and inventory balance.')
  revalidatePath('/staff/book-binding')
}
