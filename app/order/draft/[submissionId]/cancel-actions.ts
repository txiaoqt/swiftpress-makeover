'use server'

import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { requestRegisteredCustomerActiveOrderCancellation } from '../../../../lib/order/registered-customer-active-order-cancellation'

export async function cancelRegisteredCustomerActiveOrderAction(
  submissionId: unknown,
) {
  const { supabase } = await requireRegisteredCustomer()
  return {
    status: await requestRegisteredCustomerActiveOrderCancellation(
      supabase,
      submissionId,
    ),
  }
}
