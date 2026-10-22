'use server'

import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { requestRegisteredCustomerActiveOrderCancellation } from '../../../../lib/order/registered-customer-active-order-cancellation'

export async function cancelRegisteredCustomerActiveOrderAction(
  submissionId: unknown,
) {
  const { supabase } = await requireRegisteredCustomer()
  if (process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED === 'true') {
    if (typeof submissionId !== 'string' ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(submissionId)) {
      throw new Error('Order setup unavailable.')
    }
    const { data, error } = await supabase.rpc('cancel_registered_draft_for_exit', {
      p_submission_id: submissionId,
    }).abortSignal(AbortSignal.timeout(5_000))
    if (error || !['accepted', 'already_canceled', 'protected'].includes(data)) {
      throw new Error('Order setup could not be closed. Retry before leaving.')
    }
    return { status: data as 'accepted' | 'already_canceled' | 'protected' }
  }
  return {
    status: await requestRegisteredCustomerActiveOrderCancellation(
      supabase,
      submissionId,
    ),
  }
}
