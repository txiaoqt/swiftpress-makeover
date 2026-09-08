'use server'

import { revalidatePath } from 'next/cache'

import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'

export type ConfirmWalkInPaymentState = {
  status: 'idle' | 'error' | 'success'
  message: string
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export async function confirmWalkInPaymentAction(
  orderId: string,
  previousState: ConfirmWalkInPaymentState,
  formData: FormData,
): Promise<ConfirmWalkInPaymentState> {
  void previousState
  void formData
  if (!uuidPattern.test(orderId)) {
    return { status: 'error', message: 'This order is unavailable for payment confirmation.' }
  }

  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('confirm_branch_admin_walk_in_payment', {
    p_order_id: orderId,
  })

  if (error) {
    return {
      status: 'error',
      message: error.code === '42501'
        ? 'This order is unavailable for payment confirmation.'
        : 'Payment could not be confirmed. Refresh the order and verify its payment details before trying again.',
    }
  }

  if (!data || typeof data !== 'object' || Array.isArray(data)) {
    return { status: 'error', message: 'Payment was processed, but its updated state could not be verified.' }
  }

  revalidatePath('/staff')
  revalidatePath('/staff/orders')
  revalidatePath(`/staff/orders/${orderId}`)

  return { status: 'success', message: 'Payment confirmed. The order is now in the Standard Queue.' }
}
