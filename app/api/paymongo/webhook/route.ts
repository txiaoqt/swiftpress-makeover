import { parsePayMongoPaidEvent, verifyPayMongoWebhookSignature } from '../../../../lib/payments/paymongo'
import { createAdminClient } from '../../../../lib/supabase/admin'
import { logRegisteredOrderRpcDiagnostic } from '../../../../lib/order/registered-order-rpc-diagnostic'

export const runtime = 'nodejs'

export async function POST(request: Request) {
  const rawBody = await request.text()
  if (!verifyPayMongoWebhookSignature(rawBody, request.headers.get('paymongo-signature'))) {
    return Response.json({ received: false }, { status: 401 })
  }

  let payload: unknown
  try {
    payload = JSON.parse(rawBody)
  } catch {
    return Response.json({ received: false }, { status: 400 })
  }

  const event = parsePayMongoPaidEvent(payload)
  if (!event) return Response.json({ received: true, ignored: true })

  const admin = createAdminClient()
  const { data, error } = await admin.rpc('confirm_registered_customer_paymongo_payment', {
    p_payment_id: event.paymentId,
    p_checkout_session_id: event.checkoutSessionId,
    p_provider_payment_id: event.providerPaymentId,
    p_amount_centavos: event.amountCentavos,
    p_paid_at: event.paidAt,
    p_event_id: event.eventId,
    p_livemode: event.livemode,
  })

  if (error) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'confirm_registered_customer_paymongo_payment',
      stage: 'rpc_error',
      error,
      data,
    })
    return Response.json({ received: false }, { status: 500 })
  }
  return Response.json({ received: true })
}
