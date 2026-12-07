/** Provider uncertainty never supplies deletion authority. Browser close is
 * only a hint; participation and payment state come from locked DB reads. */
export type CancellationPaymentState = 'none' | 'noncollectible' | 'collectible' | 'paid' | 'unknown'
export type CancellationObservation = {
  requested: boolean; submitted: boolean; paid: boolean
  activeParticipants: boolean; paymentHandoff: boolean; explicit: boolean
  payment: CancellationPaymentState
}
export function cancellationDecision(state: CancellationObservation): 'protected' | 'reconcile' | 'cancel' {
  if (state.submitted || state.paid || state.payment === 'paid') return 'protected'
  if (!state.requested || (!state.explicit && (state.activeParticipants || state.paymentHandoff))) return 'protected'
  return state.payment === 'none' || state.payment === 'noncollectible' ? 'cancel' : 'reconcile'
}
export type CancellationWork = { submissionId: string; claimId: string }
export type CancellationPort = {
  claim(): Promise<CancellationWork | null>
  reconcile(work: CancellationWork, signal: AbortSignal): Promise<'paid' | 'noncollectible' | 'unknown'>
  finish(work: CancellationWork, outcome: 'paid' | 'noncollectible' | 'unknown'): Promise<boolean>
}
/** At most one provider reconciliation per existing maintenance invocation.
 * Uncertainty stays durable for retry. SQL rechecks state under its own lock. */
export async function runUnsubmittedCancellation(port: CancellationPort, signal: AbortSignal) {
  signal.throwIfAborted()
  const work = await port.claim()
  if (!work) return { status: 'idle' as const }
  let outcome: 'paid' | 'noncollectible' | 'unknown' = 'unknown'
  try {
    signal.throwIfAborted()
    outcome = await port.reconcile(work, signal)
    signal.throwIfAborted()
  } catch { outcome = 'unknown' }
  const recorded = await port.finish(work, outcome)
  return { status: recorded ? outcome : 'unavailable' }
}
