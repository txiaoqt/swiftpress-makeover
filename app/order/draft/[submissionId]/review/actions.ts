'use server'

import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseBookBindingCostPreview } from '../../../../../lib/order/registered-customer-book-binding-cost'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerPaymentPath,
} from '../../../../../lib/order/registered-customer-submission'
import { parseBwCostPreview } from '../../../../../lib/order/registered-customer-bw-print'
import { parseColoredCostPreview } from '../../../../../lib/order/registered-customer-colored-print'

export type ProceedResult =
  | { status: 'success'; paymentPath: string }
  | { status: 'error'; message: string }

export async function proceedBookBindingSubmission(
  submissionId: unknown,
  serviceCode: unknown,
): Promise<ProceedResult> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!normalized || !['bw_print', 'colored_print', 'book_binding'].includes(String(serviceCode))) return { status: 'error', message: 'This order is unavailable.' }

  const { supabase } = await requireRegisteredCustomer()
  const result = serviceCode === 'bw_print'
    ? await supabase.rpc('proceed_registered_customer_bw_print_submission', { p_submission_id: normalized })
    : serviceCode === 'colored_print'
      ? await supabase.rpc('proceed_registered_customer_colored_print_submission', { p_submission_id: normalized })
      : await supabase.rpc('proceed_registered_customer_book_binding_submission', { p_submission_id: normalized })
  if (result.error?.message.includes('no printable content')) {
    return { status: 'error', message: 'No printable content was detected in the uploaded document.' }
  }
  const preview = result.error
    ? null
    : serviceCode === 'bw_print'
      ? parseBwCostPreview(result.data)
      : serviceCode === 'colored_print'
        ? parseColoredCostPreview(result.data)
        : parseBookBindingCostPreview(result.data)
  if (!preview) {
    return {
      status: 'error',
      message: 'Your order could not be locked. Refresh the cost breakdown and try again.',
    }
  }

  return { status: 'success', paymentPath: registeredCustomerPaymentPath(normalized) }
}
