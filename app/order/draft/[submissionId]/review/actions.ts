'use server'

import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseBookBindingCostPreview } from '../../../../../lib/order/registered-customer-book-binding-cost'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerPaymentPath,
} from '../../../../../lib/order/registered-customer-submission'

export type ProceedResult =
  | { status: 'success'; paymentPath: string }
  | { status: 'error'; message: string }

export async function proceedBookBindingSubmission(
  submissionId: unknown,
): Promise<ProceedResult> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!normalized) return { status: 'error', message: 'This order is unavailable.' }

  const { supabase } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc(
    'proceed_registered_customer_book_binding_submission',
    { p_submission_id: normalized },
  )

  if (error || !parseBookBindingCostPreview(data)) {
    return {
      status: 'error',
      message: 'Your order could not be locked. Refresh the cost breakdown and try again.',
    }
  }

  return { status: 'success', paymentPath: registeredCustomerPaymentPath(normalized) }
}
