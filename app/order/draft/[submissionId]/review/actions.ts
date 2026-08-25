'use server'

import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseBookBindingCostPreview } from '../../../../../lib/order/registered-customer-book-binding-cost'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerPaymentPath,
} from '../../../../../lib/order/registered-customer-submission'
import { parseBwCostPreview } from '../../../../../lib/order/registered-customer-bw-print'

export type ProceedResult =
  | { status: 'success'; paymentPath: string }
  | { status: 'error'; message: string }

export async function proceedBookBindingSubmission(
  submissionId: unknown,
): Promise<ProceedResult> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!normalized) return { status: 'error', message: 'This order is unavailable.' }

  const { supabase } = await requireRegisteredCustomer()
  const bwResult = await supabase.rpc('proceed_registered_customer_bw_print_submission', { p_submission_id: normalized })
  if (bwResult.error?.message.includes('no printable content')) {
    return { status: 'error', message: 'No printable content was detected in the uploaded document.' }
  }
  const bwPreview = bwResult.error ? null : parseBwCostPreview(bwResult.data)
  const bookResult = bwPreview ? null : await supabase.rpc('proceed_registered_customer_book_binding_submission', { p_submission_id: normalized })
  const bookPreview = bookResult && !bookResult.error ? parseBookBindingCostPreview(bookResult.data) : null

  if (!bwPreview && !bookPreview) {
    return {
      status: 'error',
      message: 'Your order could not be locked. Refresh the cost breakdown and try again.',
    }
  }

  return { status: 'success', paymentPath: registeredCustomerPaymentPath(normalized) }
}
