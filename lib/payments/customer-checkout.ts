import 'server-only'
import { createAdminClient } from '../supabase/admin'
import { createPayMongoCheckout, PayMongoCheckoutError, type PayMongoCheckoutRequest } from './paymongo'

const missing = (error: {code?:string} | null) => !!error && ['PGRST202','42883'].includes(error.code ?? '')
/** Application-first compatibility; present errors or malformed contracts close admission. */
export async function customerCheckoutOpen(submissionId: string) {
  const result = await createAdminClient().rpc('customer_checkout_open', {p_submission_id:submissionId})
    .abortSignal(AbortSignal.timeout(5_000))
  if (missing(result.error)) return true
  return !result.error && result.data === true
}
export async function createCustomerCheckout(input: PayMongoCheckoutRequest) {
  const admin = createAdminClient()
  const begin = await admin.rpc('begin_customer_checkout', {p_payment_id:input.paymentId,p_request:input})
    .abortSignal(AbortSignal.timeout(5_000))
  if (missing(begin.error)) return createPayMongoCheckout(input)
  if (begin.error || !['started','legacy'].includes(begin.data)) throw new Error('Checkout admission unavailable')
  if (begin.data === 'legacy') return createPayMongoCheckout(input)
  try {
    const checkout = await createPayMongoCheckout(input)
    const saved = await admin.rpc('record_customer_checkout', {p_payment_id:input.paymentId,p_state:'attached',p_checkout_id:checkout.id})
      .abortSignal(AbortSignal.timeout(5_000))
    if (saved.error || saved.data !== true) throw new Error('Checkout dispatch could not be attached')
    return checkout
  } catch (error) {
    const definitive = error instanceof PayMongoCheckoutError && ['configuration','rejected'].includes(error.category)
    try {
      await admin.rpc('record_customer_checkout', {p_payment_id:input.paymentId,p_state:definitive?'rejected':'unknown'})
        .abortSignal(AbortSignal.timeout(5_000))
    } catch { /* A lost observation stays dispatched/unknown in the database. */ }
    console.error('swiftpress_customer_checkout_failure', {category:error instanceof PayMongoCheckoutError?error.category:'unknown',
      http_status:error instanceof PayMongoCheckoutError?error.httpStatus:undefined})
    throw error
  }
}
