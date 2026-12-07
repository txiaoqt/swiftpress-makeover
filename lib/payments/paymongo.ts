import 'server-only'

import { createHmac, timingSafeEqual } from 'node:crypto'

const checkoutIdPattern = /^cs_[A-Za-z0-9]+$/
const paymentIdPattern = /^pay_[A-Za-z0-9]+$/
const checkoutUrlPattern = /^https:\/\/checkout\.paymongo\.com\//

type RecordValue = Record<string, unknown>

function isRecord(value: unknown): value is RecordValue {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function requiredEnvironment(name: string) {
  const value = process.env[name]?.trim()
  if (!value) throw new Error(`${name} is not configured.`)
  return value
}

export function getPayMongoMode() {
  const mode = requiredEnvironment('PAYMONGO_MODE')
  if (mode !== 'test' && mode !== 'live') {
    throw new Error('PAYMONGO_MODE must be either test or live.')
  }
  return mode
}

function getPayMongoSecretKey() {
  const key = requiredEnvironment('PAYMONGO_SECRET_KEY')
  const mode = getPayMongoMode()
  const expectedPrefix = mode === 'live' ? 'sk_live_' : 'sk_test_'
  if (!key.startsWith(expectedPrefix)) {
    throw new Error('PayMongo secret key does not match PAYMONGO_MODE.')
  }
  return key
}

export type PayMongoCheckout = {
  id: string
  checkoutUrl: string
  livemode: boolean
}

export type PayMongoCheckoutRequest = {
  amountCentavos: number
  paymentId: string
  submissionId: string
  idempotencyKey: string
  successUrl: string
  cancelUrl: string
  serviceDisplayName: string
}

export class PayMongoCheckoutError extends Error {
  constructor(public readonly category: 'configuration' | 'rejected' | 'unknown' | 'invalid_response', public readonly httpStatus?: number) {
    super('PayMongo could not create a checkout session.')
  }
}

export async function createPayMongoCheckout(input: PayMongoCheckoutRequest, signal?: AbortSignal): Promise<PayMongoCheckout> {
  if (!Number.isSafeInteger(input.amountCentavos) || input.amountCentavos <= 0) {
    throw new Error('PayMongo amount must be a positive centavo integer.')
  }

  let secretKey: string
  try { secretKey = getPayMongoSecretKey() } catch { throw new PayMongoCheckoutError('configuration') }
  const response = await fetch('https://api.paymongo.com/v2/checkout_sessions', {
    method: 'POST',
    signal: AbortSignal.any([AbortSignal.timeout(15_000), ...(signal ? [signal] : [])]),
    cache: 'no-store',
    headers: {
      Authorization: `Basic ${Buffer.from(`${secretKey}:`).toString('base64')}`,
      'Content-Type': 'application/json',
      'Idempotency-Key': input.idempotencyKey,
    },
    body: JSON.stringify({
      data: {
        attributes: {
          line_items: [{
            name: `SwiftPress ${input.serviceDisplayName} order`,
            description: `${input.serviceDisplayName} service`,
            amount: input.amountCentavos,
            currency: 'PHP',
            quantity: 1,
          }],
          payment_method_types: ['gcash'],
          success_url: input.successUrl,
          cancel_url: input.cancelUrl,
          reference_number: input.paymentId,
          send_email_receipt: false,
          pass_on_fees: false,
          show_description: true,
          show_line_items: true,
          metadata: {
            payment_id: input.paymentId,
            submission_id: input.submissionId,
          },
        },
      },
    }),
  })

  const payload: unknown = await response.json().catch(() => null)
  if (!response.ok || !isRecord(payload) || !isRecord(payload.data)) {
    throw new PayMongoCheckoutError([401, 403, 422].includes(response.status) ? 'rejected' : 'unknown', response.status)
  }

  const attributes = payload.data.attributes
  const id = payload.data.id
  if (
    typeof id !== 'string' || !checkoutIdPattern.test(id) ||
    !isRecord(attributes) ||
    typeof attributes.checkout_url !== 'string' ||
    !checkoutUrlPattern.test(attributes.checkout_url) ||
    typeof attributes.livemode !== 'boolean' ||
    attributes.livemode !== (getPayMongoMode() === 'live')
  ) {
    throw new PayMongoCheckoutError('invalid_response')
  }

  return {
    id,
    checkoutUrl: attributes.checkout_url,
    livemode: attributes.livemode,
  }
}

function parseSignatureHeader(value: string) {
  const result = new Map<string, string>()
  for (const part of value.split(',')) {
    const [key, ...rest] = part.trim().split('=')
    if (key && rest.length > 0) result.set(key, rest.join('='))
  }
  return result
}

export function verifyPayMongoWebhookSignature(
  rawBody: string,
  signatureHeader: string | null,
  nowSeconds = Math.floor(Date.now() / 1000),
) {
  if (!signatureHeader) return false

  const parts = parseSignatureHeader(signatureHeader)
  const timestampText = parts.get('t')
  const mode = getPayMongoMode()
  const received = parts.get(mode === 'live' ? 'li' : 'te')
  const timestamp = Number(timestampText)

  if (
    !timestampText || !/^[0-9]+$/.test(timestampText) ||
    !Number.isSafeInteger(timestamp) ||
    Math.abs(nowSeconds - timestamp) > 300 ||
    !received || !/^[0-9a-f]{64}$/i.test(received)
  ) {
    return false
  }

  const expected = createHmac(
    'sha256',
    requiredEnvironment('PAYMONGO_WEBHOOK_SECRET'),
  ).update(`${timestampText}.${rawBody}`).digest()
  const actual = Buffer.from(received, 'hex')

  return expected.length === actual.length && timingSafeEqual(expected, actual)
}

export type VerifiedPayMongoPaymentEvent = {
  eventId: string
  livemode: boolean
  checkoutSessionId: string
  paymentId: string
  submissionId: string
  providerPaymentId: string
  amountCentavos: number
  paidAt: string
}

export function parsePayMongoPaidEvents(value: unknown): VerifiedPayMongoPaymentEvent[] | null {
  if (!isRecord(value)) return null

  // PayMongo currently documents the Developer Tools envelope and
  // still shows the legacy event envelope in parts of its reference.
  let eventType: unknown
  let eventId: unknown
  let livemode: unknown
  let session: unknown

  if (value.event_type === 'send.webhook' && isRecord(value.data)) {
    eventType = value.data.type
    eventId = value.data.id ?? `${value.data.type}:${value.data.created_at ?? ''}`
    livemode = value.data.livemode
    session = value.data.data
  } else if (isRecord(value.data) && isRecord(value.data.attributes)) {
    eventType = value.data.attributes.type
    eventId = value.data.id
    livemode = value.data.attributes.livemode
    session = value.data.attributes.data
  }

  if (
    eventType !== 'checkout_session.payment.paid' ||
    typeof eventId !== 'string' || !eventId.trim() ||
    typeof livemode !== 'boolean' ||
    livemode !== (getPayMongoMode() === 'live') ||
    !isRecord(session) || typeof session.id !== 'string' ||
    !checkoutIdPattern.test(session.id) || !isRecord(session.attributes)
  ) {
    return null
  }

  const attributes = session.attributes
  const metadata = attributes.metadata
  const payments = attributes.payments
  if (
    !isRecord(metadata) ||
    typeof metadata.payment_id !== 'string' ||
    typeof metadata.submission_id !== 'string' ||
    attributes.reference_number !== metadata.payment_id ||
    !Array.isArray(payments) || !payments.every(p=>isRecord(p) && isRecord(p.attributes) && typeof p.attributes.status==='string')
  ) {
    return null
  }

  const paidPayments = payments.filter((p)=>isRecord(p) && isRecord(p.attributes) && p.attributes.status==='paid')
  if (!paidPayments.length) return null
  const result: VerifiedPayMongoPaymentEvent[]=[]
  for (const payment of paidPayments) {
    if (!isRecord(payment)) return null
    const providerPaymentId=payment.id, paymentAttributes=payment.attributes
    if (typeof providerPaymentId!=='string' || !paymentIdPattern.test(providerPaymentId)
      || !isRecord(paymentAttributes) || !Number.isSafeInteger(paymentAttributes.amount)
      || Number(paymentAttributes.amount)<=0 || paymentAttributes.currency!=='PHP'
      || !isRecord(paymentAttributes.source) || paymentAttributes.source.type!=='gcash') return null
    const paidAtValue=paymentAttributes.paid_at
    const paidAt=typeof paidAtValue==='number' ? new Date(paidAtValue*1000) : new Date(String(paidAtValue))
    if (!Number.isFinite(paidAt.getTime())) return null
    result.push({eventId,livemode,checkoutSessionId:session.id,paymentId:metadata.payment_id,
      submissionId:metadata.submission_id,providerPaymentId,amountCentavos:Number(paymentAttributes.amount),paidAt:paidAt.toISOString()})
  }
  return result
}
export function parsePayMongoPaidEvent(value:unknown): VerifiedPayMongoPaymentEvent|null {
 const events=parsePayMongoPaidEvents(value)
 return events?.length===1 ? events[0] : null
}

export function isPayMongoPaidNotification(value: unknown) {
 if (!isRecord(value) || !isRecord(value.data)) return false
 return value.event_type === 'send.webhook' ? value.data.type === 'checkout_session.payment.paid'
  : isRecord(value.data.attributes) && value.data.attributes.type === 'checkout_session.payment.paid'
}

/** Provider-side noncollectibility is checked independently of browser returns. */
export async function closePayMongoCheckout(checkoutId: string, signal: AbortSignal): Promise<'paid' | 'noncollectible' | 'unknown'> {
  if (!checkoutIdPattern.test(checkoutId)) return 'unknown'
  const headers = { Authorization: `Basic ${Buffer.from(`${getPayMongoSecretKey()}:`).toString('base64')}` }
  const url = `https://api.paymongo.com/v1/checkout_sessions/${checkoutId}`
  async function read(method: 'GET' | 'POST') {
    const response = await fetch(method === 'POST' ? `${url}/expire` : url, {
      method, headers, cache: 'no-store', redirect: 'error',
      signal: AbortSignal.any([signal, AbortSignal.timeout(10_000)]),
    })
    const body: unknown = await response.json().catch(() => null)
    if (!response.ok || !isRecord(body) || !isRecord(body.data) || body.data.id !== checkoutId ||
        !isRecord(body.data.attributes) || body.data.attributes.livemode !== (getPayMongoMode() === 'live')) return null
    return body.data.attributes
  }
  function state(attributes: RecordValue | null): 'paid' | 'noncollectible' | 'unknown' {
    if (!attributes) return 'unknown'
    if (attributes.status === 'paid') return 'paid'
    const intent = isRecord(attributes.payment_intent) && isRecord(attributes.payment_intent.attributes)
      ? attributes.payment_intent.attributes : null
    if (intent?.status === 'succeeded') return 'paid'
    if (Array.isArray(attributes.payments) && attributes.payments.some(payment => isRecord(payment) &&
        isRecord(payment.attributes) && payment.attributes.status === 'paid')) return 'paid'
    // An expired session with processing/unknown intent is not finality proof.
    if (attributes.status === 'expired' && intent &&
        intent.status === 'cancelled' && Array.isArray(attributes.payments) &&
        attributes.payments.every(payment => isRecord(payment) && isRecord(payment.attributes) && payment.attributes.status === 'failed')) return 'noncollectible'
    return 'unknown'
  }
  const before = await read('GET')
  const observed = state(before)
  if (observed !== 'unknown') return observed
  if (before?.status !== 'active') return 'unknown'
  await read('POST')
  // Re-read after expiration so an in-flight successful payment wins.
  return state(await read('GET'))
}
