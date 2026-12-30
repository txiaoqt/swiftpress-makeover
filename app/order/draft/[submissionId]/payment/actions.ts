'use server'

import { createAdminClient } from '../../../../../lib/supabase/admin'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { PayMongoCheckoutError } from '../../../../../lib/payments/paymongo'
import { createCustomerCheckout, customerCheckoutOpen } from '../../../../../lib/payments/customer-checkout'
import { getSiteUrl } from '../../../../../lib/supabase/config'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerPaymentReturnPath,
  registeredCustomerReviewPath,
} from '../../../../../lib/order/registered-customer-submission'
import { logRegisteredOrderRpcDiagnostic } from '../../../../../lib/order/registered-order-rpc-diagnostic'

import { readFinancialState } from '../../../../../lib/payments/mr08-financial-reader'
import { parseFinancialState, type FinancialState } from '../../../../../lib/payments/mr08-financial-state'

type RecordValue = Record<string, unknown>
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function isRecord(value: unknown): value is RecordValue {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export type PaymentState = {
  financial: FinancialState | null
  requiresFinancialContract: boolean
  submissionId: string
  submissionStatus: 'payment_pending' | 'converted'
  totalAmount: number
  paymentId: string | null
  paymentStatus: 'pending' | 'successful' | 'failed' | 'expired' | null
  orderId: string | null
  orderReference: string | null
  orderStatus: string | null
}

function parseMoney(value: unknown) {
  if (typeof value === 'number' && Number.isFinite(value)) return value
  if (typeof value === 'string' && /^\d+(?:\.\d{1,2})?$/.test(value)) return Number(value)
  return null
}

function parsePaymentState(value: unknown): PaymentState | null {
  if (!isRecord(value) || !uuidPattern.test(String(value.submission_id))) return null
  if (value.submission_status !== 'payment_pending' && value.submission_status !== 'converted') return null
  const totalAmount = parseMoney(value.total_amount)
  if (totalAmount === null || totalAmount <= 0) return null
  const nullableUuid = (candidate: unknown) => candidate === null || (typeof candidate === 'string' && uuidPattern.test(candidate))
  if (!nullableUuid(value.payment_id) || !nullableUuid(value.order_id)) return null
  if (value.payment_status !== null && value.payment_status !== 'pending' && value.payment_status !== 'successful' && value.payment_status !== 'failed' && value.payment_status !== 'expired') return null
  if (value.order_reference !== null && typeof value.order_reference !== 'string') return null
  if (value.order_status !== null && typeof value.order_status !== 'string') return null
  return {
    financial: null,
    requiresFinancialContract: value.payment_arrangement === 'installments',
    submissionId: String(value.submission_id),
    submissionStatus: value.submission_status,
    totalAmount,
    paymentId: value.payment_id as string | null,
    paymentStatus: value.payment_status,
    orderId: value.order_id as string | null,
    orderReference: value.order_reference as string | null,
    orderStatus: value.order_status as string | null,
  }
}

export async function readRegisteredCustomerPaymentState(submissionId: unknown) {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!normalized) return null
  const { supabase } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc('get_registered_customer_payment_state', {
    p_submission_id: normalized,
  })
  const state = error ? null : parsePaymentState(data)
  if (state) {
    state.financial=await readFinancialState(supabase,normalized)
    if (!state.financial && state.requiresFinancialContract) throw new Error('Installment information is temporarily unavailable. Payment remains blocked.')
  }
  return state
}

export async function startPayMongoCheckout(submissionId: unknown): Promise<
  | { status: 'success'; checkoutUrl: string }
  | { status: 'error'; message: string }
> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!normalized) return { status: 'error', message: 'This payment is unavailable.' }

  const { supabase } = await requireRegisteredCustomer()
  const mode=await supabase.rpc('gcash_simulation_mode')
  if (mode.error || mode.data!==false) return {status:'error',message:'Refresh the checkout to verify the current payment mode.'}
  let financial: FinancialState | null
  try { financial=await readFinancialState(supabase,normalized) } catch {
    return {status:'error',message:'Payment information could not be verified. Please refresh or contact the branch.'}
  }
  if (financial?.collection_blocked) return {status:'error',message:'Further collection is unavailable for this order.'}
  if (financial?.order_id && !financial.balance_due) return {status:'error',message:'The remaining balance becomes payable when your order is Ready for Claiming.'}
  const { data, error } = await supabase.rpc(
    'get_or_create_registered_customer_paymongo_payment',
    { p_submission_id: normalized },
  )
  if (error) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'get_or_create_registered_customer_paymongo_payment',
      stage: 'rpc_error',
      error,
      data,
    })
  } else if (!isRecord(data)) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'get_or_create_registered_customer_paymongo_payment',
      stage: 'parser_rejection',
      error: null,
      data,
    })
  }
  if (error || !isRecord(data)) {
    return { status: 'error', message: 'Payment could not be prepared. Please try again.' }
  }

  if (!financial && (data.arrangement === 'installments' || (data.installment_kind && data.installment_kind !== 'full'))) {
    return {status:'error',message:'Installment information is temporarily unavailable. Payment remains blocked.'}
  }
  if (!await customerCheckoutOpen(normalized)) return {status:'error',message:'This ordering session has ended.'}
  if (typeof data.checkout_url === 'string' && /^https:\/\/checkout\.paymongo\.com\//.test(data.checkout_url)) {
    return { status: 'success', checkoutUrl: data.checkout_url }
  }

  const amountCentavos = Number(data.amount_centavos)
  if (
    typeof data.payment_id !== 'string' || !uuidPattern.test(data.payment_id) ||
    typeof data.idempotency_key !== 'string' || !data.idempotency_key ||
    !Number.isSafeInteger(amountCentavos) || amountCentavos <= 0
    || typeof data.service_display_name !== 'string' || !data.service_display_name.trim()
  ) {
    return { status: 'error', message: 'Payment details are inconsistent. Please contact SwiftPress.' }
  }

  try {
    const siteUrl = getSiteUrl()
    const paymentPath = financial?.order_id ? `/orders/${financial.order_id}` : registeredCustomerPaymentReturnPath(normalized)
    const checkout = await createCustomerCheckout({
      amountCentavos,
      paymentId: data.payment_id,
      submissionId: normalized,
      idempotencyKey: data.idempotency_key,
      successUrl: `${siteUrl}${paymentPath}?returned=success`,
      cancelUrl: `${siteUrl}${financial?.order_id ? paymentPath : registeredCustomerReviewPath(normalized)}?payment=cancelled`,
      serviceDisplayName: data.service_display_name,
    })

    const { data: attached, error: attachError } = await supabase.rpc(
      'attach_registered_customer_paymongo_checkout',
      {
        p_payment_id: data.payment_id,
        p_checkout_session_id: checkout.id,
        p_checkout_url: checkout.checkoutUrl,
      },
    )
    if (attachError || !isRecord(attached) || attached.checkout_url !== checkout.checkoutUrl) {
      return { status: 'error', message: 'Payment checkout could not be saved. Please try again.' }
    }

    return { status: 'success', checkoutUrl: checkout.checkoutUrl }
  } catch (error) {
    if (error instanceof PayMongoCheckoutError && (error.httpStatus === 401 || error.category === 'configuration')) {
      return { status: 'error', message: 'The shop could not connect to PayMongo. Checkout did not open. Please contact the branch for help.' }
    }
    return { status: 'error', message: 'PayMongo is temporarily unavailable. Your order remains safely locked.' }
  }
}

export async function selectPaymentArrangement(submissionId:string, arrangement:'full'|'installments') {
 const normalized=normalizeRegisteredCustomerSubmissionId(submissionId)
 if (!normalized) return {status:'error' as const,message:'This arrangement is unavailable.'}
 const {supabase}=await requireRegisteredCustomer()
 const {data,error}=await supabase.rpc('select_mr08_payment_arrangement',{p_submission_id:normalized,p_arrangement:arrangement})
 const state=error?null:parseFinancialState(data)
 if (!state) return {status:'error' as const,message:'The arrangement could not be changed. Earlier attempts must be resolved before switching.'}
 return {status:'success' as const,state}
}

export async function simulateGcash(submissionId: string, expected: number, kind: string): Promise<string|null> {
  const id=normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!id || !Number.isSafeInteger(expected) || expected<=0 || !['full','deposit','balance'].includes(kind)) return null
  const {supabase,customerId}=await requireRegisteredCustomer()
  const mode=await supabase.rpc('gcash_simulation_mode')
  if(mode.error || mode.data!==true) return null
  const state=await readFinancialState(supabase,id)
  if(!state || state.collection_blocked || state.settled || (state.order_id && !state.balance_due)) return null
  const attempt=await supabase.rpc('get_or_create_registered_customer_paymongo_payment',{p_submission_id:id})
  const p=attempt.data
  if(attempt.error || !isRecord(p) || p.amount_centavos!==expected || p.installment_kind!==kind ||
    typeof p.payment_id!=='string' || !uuidPattern.test(p.payment_id) || p.provider_reference || p.checkout_url) return null
  const result=await createAdminClient().rpc('settle_gcash_simulation',{
    p_customer:customerId,p_submission:id,p_payment:p.payment_id,
  })
  return !result.error && typeof result.data==='string' && uuidPattern.test(result.data) ? result.data : null
}
