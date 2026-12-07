'use server'

import { redirect } from 'next/navigation'

import {
  readGuestCredentials,
  setGuestOrderAnchor,
} from '../../../../../../lib/auth/guest-session'
import { createCustomerCheckout, customerCheckoutOpen } from '../../../../../../lib/payments/customer-checkout'
import { createAdminClient } from '../../../../../../lib/supabase/admin'
import { getSiteUrl } from '../../../../../../lib/supabase/config'

type RecordValue = Record<string, unknown>

const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const isRecord = (value: unknown): value is RecordValue =>
  typeof value === 'object' && value !== null && !Array.isArray(value)

export type GuestPaymentMethod = 'cash' | 'gcash_counter' | 'gcash_online'
export type GuestPaymentState = {
  submissionId: string
  submissionStatus: 'payment_pending' | 'converted'
  serviceCode: string
  totalAmount: number
  paymentId: string | null
  paymentMethod: GuestPaymentMethod | null
  paymentStatus: 'pending' | 'successful' | 'failed' | 'expired' | null
  checkoutUrl: string | null
  orderId: string | null
  orderReference: string | null
  orderStatus:
    | 'pending'
    | 'confirmed'
    | 'processing'
    | 'ready_for_claiming'
    | 'completed'
    | null
}
function parseState(value: unknown): GuestPaymentState | null {
  if (
    !isRecord(value) ||
    !uuid.test(String(value.submission_id)) ||
    !['payment_pending', 'converted'].includes(String(value.submission_status))
  ) return null

  const totalAmount = Number(value.total_amount)
  if (!Number.isFinite(totalAmount) || totalAmount <= 0) return null

  return {
    submissionId: String(value.submission_id),
    submissionStatus: value.submission_status as GuestPaymentState['submissionStatus'],
    serviceCode: String(value.service_code),
    totalAmount,
    paymentId:
      typeof value.payment_id === 'string' && uuid.test(value.payment_id)
        ? value.payment_id
        : null,
    paymentMethod: ['cash', 'gcash_counter', 'gcash_online'].includes(
      String(value.payment_method),
    )
      ? value.payment_method as GuestPaymentMethod
      : null,
    paymentStatus: ['pending', 'successful', 'failed', 'expired'].includes(
      String(value.payment_status),
    )
      ? value.payment_status as GuestPaymentState['paymentStatus']
      : null,
    checkoutUrl:
      typeof value.checkout_url === 'string' ? value.checkout_url : null,
    orderId:
      typeof value.order_id === 'string' && uuid.test(value.order_id)
        ? value.order_id
        : null,
    orderReference:
      typeof value.order_reference === 'string' ? value.order_reference : null,
    orderStatus: [
      'pending',
      'confirmed',
      'processing',
      'ready_for_claiming',
      'completed',
    ].includes(String(value.order_status))
      ? value.order_status as GuestPaymentState['orderStatus']
      : null,
  }
}

async function context() {
  const credentials = await readGuestCredentials()
  if (!credentials) redirect('/guest/session-ended')
  return { credentials, admin: createAdminClient() }
}

export async function readGuestPaymentState(submissionId: string) {
  if (!uuid.test(submissionId)) return null
  const { credentials, admin } = await context()
  const { data, error } = await admin.rpc('get_guest_payment_state', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_submission_id: submissionId,
  })
  if (error?.code === '28000') redirect('/guest/session-ended')
  return error ? null : parseState(data)
}

export async function selectGuestPayment(
  submissionId: string,
  method: GuestPaymentMethod,
) {
  if (!uuid.test(submissionId)) {
    return { status: 'error' as const, message: 'This payment is unavailable.' }
  }

  const { credentials, admin } = await context()
  const { data, error } = await admin.rpc('select_guest_payment', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_submission_id: submissionId,
    p_method: method,
  })
  if (error?.code === '28000') redirect('/guest/session-ended')
  if (error || !isRecord(data)) {
    return {
      status: 'error' as const,
      message: 'Payment selection could not be saved.',
    }
  }

  const orderId =
    typeof data.order_id === 'string' && uuid.test(data.order_id)
      ? data.order_id
      : null
  if (!orderId) {
    return {
      status: 'error' as const,
      message: 'Payment details are inconsistent.',
    }
  }
  await setGuestOrderAnchor(orderId)

  if (method !== 'gcash_online') {
    return {
      status: 'pending' as const,
      message:
        method === 'cash'
          ? 'Cash payment is awaiting confirmation by branch staff.'
          : 'Counter GCash payment is awaiting confirmation by branch staff.',
    }
  }

  if (!await customerCheckoutOpen(submissionId)) return {status:'error' as const,message:'This ordering session has ended.'}

  if (
    typeof data.checkout_url === 'string' &&
    /^https:\/\/checkout\.paymongo\.com\//.test(data.checkout_url)
  ) {
    return { status: 'checkout' as const, checkoutUrl: data.checkout_url }
  }

  const cents = Number(data.amount_centavos)
  if (
    typeof data.payment_id !== 'string' ||
    !uuid.test(data.payment_id) ||
    typeof data.idempotency_key !== 'string' ||
    !Number.isSafeInteger(cents) ||
    cents <= 0 ||
    typeof data.service_display_name !== 'string'
  ) {
    return {
      status: 'error' as const,
      message: 'Payment details are inconsistent.',
    }
  }

  try {
    const site = getSiteUrl()
    const path = `/guest/order/draft/${submissionId}/payment`
    const checkout = await createCustomerCheckout({
      amountCentavos: cents,
      paymentId: data.payment_id,
      submissionId,
      idempotencyKey: data.idempotency_key,
      successUrl: `${site}${path}?returned=success`,
      cancelUrl: `${site}${path}?payment=cancelled`,
      serviceDisplayName: data.service_display_name,
    })
    const attached = await admin.rpc('attach_guest_paymongo_checkout', {
      p_session_id: credentials.sessionId,
      p_access_token: credentials.token,
      p_payment_id: data.payment_id,
      p_checkout_session_id: checkout.id,
      p_checkout_url: checkout.checkoutUrl,
    })
    if (attached.error) {
      return {
        status: 'error' as const,
        message: 'Payment checkout could not be saved.',
      }
    }
    return { status: 'checkout' as const, checkoutUrl: checkout.checkoutUrl }
  } catch {
    return {
      status: 'error' as const,
      message:
        'PayMongo is temporarily unavailable. Your order remains safely locked.',
    }
  }
}
