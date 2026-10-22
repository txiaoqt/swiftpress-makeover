import { catalogIdentity, catalogPath, type CatalogObject } from './abandoned-draft-storage-discovery'
import type { OperationalEvidence, RemovalResult, EventualOutcome } from './abandoned-draft-eventual-cleanup'

export type HistoricalClaim = CatalogObject & {
  authorization_id: string; claim_id: string; generation: 1 | 2; file_id: string
}
export interface HistoricalCleanupPort {
  available(): Promise<boolean>
  claim(): Promise<unknown>
  info(path: string): Promise<{ data: unknown; error: unknown }>
  dispatch(claim: HistoricalClaim): Promise<boolean>
  remove(claim: CatalogObject): Promise<RemovalResult>
  absent(claim: CatalogObject): Promise<{ http_status: number; status: number; code: string } | null>
  record(claim: HistoricalClaim, outcome: EventualOutcome, evidence: OperationalEvidence): Promise<boolean>
}
export function parseHistoricalClaim(value: unknown): HistoricalClaim | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const r = value as Record<string, unknown>
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
  if (r.protocol !== 1 || r.policy !== 'historical_qa_risk_accepted' || r.bucket !== 'order-files'
    || r.provider_writer_closure !== false || !catalogPath(r.path) || ![1, 2].includes(Number(r.generation))
    || !['authorization_id', 'claim_id', 'file_id', 'object_id'].every(k => typeof r[k] === 'string' && uuid.test(r[k] as string))
    || typeof r.storage_version !== 'string' || !r.storage_version.trim() || r.storage_version.length > 128
    || !Number.isSafeInteger(r.bytes) || Number(r.bytes) < 0) return null
  if (r.generation !== 1 && r.generation !== 2) return null
  return r as unknown as HistoricalClaim
}
/** Separate, Human-authorized QA policy. Claim consumes its generation before
 * external I/O; dispatch rechecks protections and records the sole DELETE slot.
 * No reclaims, retries, inferred writer finality or permanent-erasure claim. */
export async function executeHistoricalCleanup(port: HistoricalCleanupPort, signal: AbortSignal) {
  signal.throwIfAborted()
  if (!await port.available()) return { status: 'unavailable', objects: 0 }
  signal.throwIfAborted()
  const raw = await port.claim()
  if (raw === null) return { status: 'idle', objects: 0 }
  const claim = parseHistoricalClaim(raw)
  if (!claim) throw new Error('Invalid historical QA authorization')
  let outcome: EventualOutcome = 'identity_mismatch'
  const evidence: OperationalEvidence = { protocol: 2, provider_version: '1.80.2', response: null,
    absent: false, absence_response: null, physical_erasure: false }
  let failure: unknown, failed = false, attempted = false
  try {
    signal.throwIfAborted()
    const current = await port.info(claim.path)
    const actual = current.error ? null : catalogIdentity(current.data, claim.path, claim.object_id)
    if (actual && actual.storage_version === claim.storage_version && actual.bytes === claim.bytes) {
      signal.throwIfAborted()
      if (await port.dispatch(claim)) {
        signal.throwIfAborted()
        // The database already consumed the sole dispatch. A process crash or
        // timeout here can never return this generation to an executable state.
        attempted = true; outcome = 'uncertain'
        const removed = await port.remove(claim)
        outcome = removed.outcome; evidence.response = removed.response
        if (outcome === 'acknowledged') {
          outcome = 'uncertain'; signal.throwIfAborted()
          const absence = await port.absent(claim)
          evidence.absence_response = absence
          evidence.absent = (absence?.http_status === 400 || absence?.http_status === 404)
            && absence.status === 404 && absence.code === 'NoSuchKey'
          if (evidence.absent) outcome = 'acknowledged'
        }
      }
    }
  } catch (error) { failed = true; failure = error }
  let recorded = false, recordingFailure: unknown
  try { recorded = await port.record(claim, outcome, evidence) } catch (error) { recordingFailure = error }
  if (!recorded) throw new AggregateError([...(failed ? [failure] : []), ...(recordingFailure ? [recordingFailure] : [])],
    'Historical QA observation unconfirmed; Human review required; never repeat DELETE')
  if (failed) throw failure
  return { status: evidence.absent ? 'operationally_absent' : outcome, objects: attempted ? 1 : 0 }
}
