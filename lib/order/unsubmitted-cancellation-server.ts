import 'server-only'

import { createAdminClient } from '../supabase/admin'
import { getSiteUrl } from '../supabase/config'
import { closePayMongoCheckout, createPayMongoCheckout, type PayMongoCheckoutRequest } from '../payments/paymongo'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const checkoutId = /^cs_[A-Za-z0-9]+$/
function record(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === 'object' && !Array.isArray(value)
}
type Attempt = {
  payment_id: string; state: string; checkout_id: string | null; uncertain: boolean
  request: PayMongoCheckoutRequest; recovery_before: string | null
}
type Work = { protocol: 1; submission_id: string; claim_id: string; payments: Attempt[] }
/** Validate every request before making any provider call. Legacy requests may
 * identify known checkouts, but cannot be replayed without the original journal. */
export function parseCustomerCancellationWork(value: unknown, origin: string): Work | null {
  if (!record(value) || value.protocol !== 1 || typeof value.submission_id !== 'string' || !uuid.test(value.submission_id)
      || typeof value.claim_id !== 'string' || !uuid.test(value.claim_id) || !Array.isArray(value.payments) || value.payments.length > 10) return null
  const seen = new Set<string>()
  for (const p of value.payments) {
    if (!record(p) || typeof p.payment_id !== 'string' || !uuid.test(p.payment_id) || seen.has(p.payment_id)
        || !['dispatched', 'unknown', 'attached', 'rejected', 'noncollectible', 'paid'].includes(String(p.state))
        || typeof p.uncertain !== 'boolean' || (p.checkout_id !== null && (typeof p.checkout_id !== 'string' || !checkoutId.test(p.checkout_id)))
        || (p.recovery_before !== null && (typeof p.recovery_before !== 'string' || !Number.isFinite(Date.parse(p.recovery_before))))
        || !record(p.request)) return null
    const r = p.request
    if (r.paymentId !== p.payment_id || r.submissionId !== value.submission_id || typeof r.idempotencyKey !== 'string' || !r.idempotencyKey.trim()
        || !Number.isSafeInteger(r.amountCentavos) || Number(r.amountCentavos) <= 0
        || typeof r.serviceDisplayName !== 'string' || !r.serviceDisplayName.trim()) return null
    for (const key of ['successUrl', 'cancelUrl']) {
      if (typeof r[key] !== 'string') return null
      try { const url = new URL(r[key]); if (url.origin !== origin || url.username || url.password) return null } catch { return null }
    }
    seen.add(p.payment_id)
  }
  return value as Work
}

/** One claim, bounded network work and a separate durable recorder. This adapter
 * has no Storage capability; existing cleanup still proves writer/object finality. */
export async function reconcileCustomerOrderCancellation(budget: AbortSignal, executionBudget: AbortSignal) {
  const origin = new URL(getSiteUrl()).origin
  const admin = createAdminClient()
  const claim = await admin.rpc('claim_customer_order_cancellation', { p_site_url: origin })
    .abortSignal(AbortSignal.any([budget, AbortSignal.timeout(5_000)]))
  if (claim.error && ['PGRST202', '42883'].includes(claim.error.code ?? '')) return { status: 'idle' as const }
  if (claim.error) return { status: 'unavailable' as const }
  if (claim.data === null) return { status: 'idle' as const }
  const work = parseCustomerCancellationWork(claim.data, origin)
  if (!work) return { status: 'unavailable' as const }
  const observations: { payment_id: string; checkout_id?: string; state: string }[] = []
  for (const attempt of work.payments) {
    let id = attempt.checkout_id
    let state: 'paid' | 'noncollectible' | 'unknown' = 'unknown'
    try {
      budget.throwIfAborted()
      if (attempt.state === 'rejected' && !attempt.uncertain && !id) state = 'noncollectible'
      else {
        if (!id && attempt.recovery_before && Date.parse(attempt.recovery_before) > Date.now()) {
          // PayMongo keys expire after 24h. Never replay outside the original
          // conservative 23h journal window or reconstruct a legacy request.
          const recovered = await createPayMongoCheckout(attempt.request, budget)
          const saved = await admin.rpc('record_customer_checkout_recovery', {
            p_claim: work.claim_id, p_payment_id: attempt.payment_id, p_checkout_id: recovered.id, p_checkout_url: recovered.checkoutUrl,
          }).abortSignal(AbortSignal.any([budget, AbortSignal.timeout(5_000)]))
          if (saved.error || saved.data !== true) throw new Error('Checkout recovery attachment unavailable')
          id = recovered.id
        }
        if (id) {
          // The create response may have been journaled just before the browser's
          // public attachment lost its race with cancellation. Preserve the same
          // provider identity so a signed late callback remains auditable.
          const attached = await admin.rpc('record_customer_checkout_recovery', {
            p_claim: work.claim_id, p_payment_id: attempt.payment_id, p_checkout_id: id, p_checkout_url: null,
          }).abortSignal(AbortSignal.any([budget, AbortSignal.timeout(5_000)]))
          if (attached.error || attached.data !== true) throw new Error('Checkout identity unavailable')
          state = await closePayMongoCheckout(id, budget)
        }
      }
    } catch { state = 'unknown' }
    observations.push({ payment_id: attempt.payment_id, ...(id ? { checkout_id: id } : {}), state })
  }
  const result = await admin.rpc('finish_customer_order_cancellation', { p_claim: work.claim_id, p_observations: observations })
    .abortSignal(AbortSignal.any([executionBudget, AbortSignal.timeout(5_000)]))
  return { status: result.error || result.data !== true ? 'unavailable' as const : 'reconciled' as const }
}
