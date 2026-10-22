import { catalogIdentity, catalogPath, type CatalogObject } from './abandoned-draft-storage-discovery'

export type EventualClaim = CatalogObject & { execution_id: string; attempt_id: string; claim_id: string }
export type OperationalEvidence = { protocol: 2; provider_version: '1.80.2'; response: unknown; absent: boolean; absence_response: unknown; physical_erasure: false }
export type RemovalResult = { outcome: 'acknowledged' | 'rejected' | 'uncertain' | 'identity_mismatch'; response: unknown }
export type EventualOutcome = 'acknowledged' | 'rejected' | 'uncertain' | 'identity_mismatch'
export interface EventualCleanupPort {
  available(): Promise<boolean>
  claim(): Promise<unknown>
  info(path: string): Promise<{ data: unknown; error: unknown }>
  recheck(claim: EventualClaim): Promise<boolean>
  remove(claim: EventualClaim): Promise<RemovalResult>
  absent(claim: EventualClaim): Promise<{ http_status: number; status: number; code: string } | null>
  observe(claim: EventualClaim, outcome: EventualOutcome, evidence: OperationalEvidence): Promise<boolean>
}
export function parseEventualClaim(v: unknown): EventualClaim | null {
  if (!v || typeof v !== 'object' || Array.isArray(v)) return null
  const r = v as Record<string, unknown>, u = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
  if (r.protocol !== 2 || r.policy !== 'eventual_observation' || r.bucket !== 'order-files' || !catalogPath(r.path)
    || !['execution_id', 'attempt_id', 'claim_id', 'object_id'].every(k => typeof r[k] === 'string' && u.test(r[k] as string))
    || typeof r.storage_version !== 'string' || !r.storage_version.trim() || r.storage_version.length > 128
    || !Number.isSafeInteger(r.bytes) || (r.bytes as number) < 0) return null
  if (!(r.path.endsWith('/' + String(r.attempt_id)) || r.path.endsWith('/' + String(r.attempt_id) + '.pdf'))) return null
  return r as unknown as EventualClaim
}
/** Deliberately separate from permanent-finality finalization. One object per
 * invocation, no retry. An acknowledgement is retained as an observation only. */
export async function executeEventualCleanup(port: EventualCleanupPort, signal: AbortSignal) {
  signal.throwIfAborted()
  if (!await port.available()) return { status: 'unavailable', objects: 0 } as const
  signal.throwIfAborted()
  const raw = await port.claim()
  if (raw === null) return { status: 'idle', objects: 0 } as const
  const claim = parseEventualClaim(raw)
  if (!claim) throw new Error('Invalid operational retirement claim')
  let outcome: EventualOutcome = 'identity_mismatch'
  const evidence: OperationalEvidence = { protocol: 2, provider_version: '1.80.2', response: null, absent: false, absence_response: null, physical_erasure: false }
  const dispatch = async () => {
    const current = await port.info(claim.path)
    const actual = current.error ? null : catalogIdentity(current.data, claim.path, claim.object_id)
    if (!actual || actual.storage_version !== claim.storage_version || actual.bytes !== claim.bytes) {
      outcome = 'identity_mismatch'
      return { status: 'protected', objects: 0 } as const
    }
    signal.throwIfAborted()
    if (!await port.recheck(claim)) return { status: 'protected', objects: 0 } as const
    signal.throwIfAborted()
    outcome = 'uncertain'
    const removed = await port.remove(claim)
    outcome = removed.outcome
    evidence.response = removed.response
    if (outcome === 'acknowledged') {
      outcome = 'uncertain'
      signal.throwIfAborted()
      // An independent authorized info request is operational evidence only.
      const absence = await port.absent(claim)
      evidence.absence_response = absence
      evidence.absent = (absence?.http_status === 400 || absence?.http_status === 404)
        && absence.status === 404 && absence.code === 'NoSuchKey'
      if (evidence.absent) outcome = 'acknowledged'
    }
    return { status: evidence.absent ? 'operationally_absent' : outcome, objects: 1 } as const
  }
  let failed = false, failure: unknown
  let result: { status: string; objects: number } = { status: 'protected', objects: 0 }
  try { result = await dispatch() } catch (e) { failed = true; failure = e }
  // Preserve the original failure even if independent observation also fails.
  let recorded = false, recordingFailure: unknown
  try { recorded = await port.observe(claim, outcome, evidence) } catch (e) { recordingFailure = e }
  if (!recorded) throw new AggregateError([...(failed ? [failure] : []), ...(recordingFailure ? [recordingFailure] : [])],
    'Operational cleanup observation unconfirmed; preserve lease')
  if (failed) throw failure
  return result
}
