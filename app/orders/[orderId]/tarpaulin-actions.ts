'use server'

import { revalidatePath } from '@/web/invalidation'
import { requireRegisteredCustomer } from '../../../lib/auth/registered-customer'
import { tarpaulinSha, tarpaulinUuid } from '../../../lib/order/registered-customer-tarpaulin'

export async function approveTarpaulinRevisionAction(formData: FormData) {
  const orderId = formData.get('order_id')
  const version = Number(formData.get('expected_version'))
  const sha = formData.get('expected_sha256_hex')
  if (typeof orderId !== 'string' || !tarpaulinUuid.test(orderId) || !Number.isSafeInteger(version) || version < 1 || typeof sha !== 'string' || !tarpaulinSha.test(sha)) {
    throw new Error('The reviewed artwork identity is invalid.')
  }
  const { supabase } = await requireRegisteredCustomer()
  const { error } = await supabase.rpc('approve_tarpaulin_layout_revision', {
    p_order_id: orderId, p_expected_version: version, p_expected_sha256_hex: sha,
  })
  if (error) throw new Error('Approval failed because the revision changed or is no longer eligible. Refresh and review the latest artwork.')
  revalidatePath(`/orders/${orderId}`)
  revalidatePath('/staff/tarpaulin')
}

export async function requestTarpaulinRevisionChangesAction(formData: FormData) {
  const orderId = formData.get('order_id')
  const version = Number(formData.get('expected_version'))
  const sha = formData.get('expected_sha256_hex')
  const request = formData.get('change_request')
  const normalizedRequest = typeof request === 'string' ? request.normalize('NFKC').trim() : ''
  if (typeof orderId !== 'string' || !tarpaulinUuid.test(orderId) || !Number.isSafeInteger(version) || version < 1 ||
      typeof sha !== 'string' || !tarpaulinSha.test(sha) || !normalizedRequest || normalizedRequest.length > 1000) {
    throw new Error('Describe the requested artwork changes in 1,000 characters or fewer.')
  }
  const { supabase } = await requireRegisteredCustomer()
  const { error } = await supabase.rpc('request_tarpaulin_layout_revision_changes', {
    p_order_id: orderId,
    p_expected_version: version,
    p_expected_sha256_hex: sha,
    p_change_request: normalizedRequest,
  })
  if (error) throw new Error('The request could not be recorded because the revision changed or is no longer eligible. Refresh and review the latest artwork.')
  revalidatePath(`/orders/${orderId}`)
  revalidatePath('/staff/tarpaulin')
  revalidatePath(`/staff/tarpaulin/${orderId}`)
}
