import { catalogIdentity } from './abandoned-draft-storage-discovery'
import { parseEventualClaim, type EventualClaim, type RemovalResult } from './abandoned-draft-eventual-cleanup'

type RetryClaim = EventualClaim & { protocol: 3; dispatch_before: string; probe_only: boolean; policy?: string; bucket?: string; source_type?: 'legacy' | 'managed_handoff'; submission_id?: string; writer_attempt_id?: string; handoff_source_queue?: string; handoff_source_digest?: string }
type Outcome = 'absent' | 'acknowledged' | 'rejected' | 'uncertain' | 'identity_mismatch' | 'protected'
export type RetryEvidence = { protocol: 3; physical_erasure: false; response: unknown; absent: boolean; absence_response: unknown }
export interface EventualRetryPort {
  available(): Promise<boolean>
  claim(): Promise<unknown>
  info(path: string): Promise<{ data: unknown; error: unknown }>
  dispatch(claim: RetryClaim, deleting: boolean): Promise<boolean>
  remove(claim: RetryClaim): Promise<RemovalResult>
  absent(claim: RetryClaim): Promise<{ http_status: number; status: number; code: string } | null>
  observe(claim: RetryClaim, outcome: Outcome, evidence: RetryEvidence): Promise<boolean>
}
/** One bounded generation per invocation. A later invocation always observes
 * Storage again and acquires fresh authority; it never replays an old permit. */
export async function executeEventualRetry(port: EventualRetryPort, signal: AbortSignal) {
  signal.throwIfAborted()
  if (!await port.available()) return { status: 'unavailable', objects: 0 }
  signal.throwIfAborted()
  const raw = await port.claim()
  if (raw === null) return { status: 'idle', objects: 0 }
  const value = raw as Partial<RetryClaim>
  const uuid = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
  const identity = new RegExp('^' + uuid + '$')
  const original = new RegExp('^registered/' + uuid + '/' + uuid + '/[1-9][0-9]*/' + uuid + '$')
  const guest = new RegExp('^walk-in/' + uuid + '/' + uuid + '/[1-9][0-9]*/' + uuid + '$')
  const preview = new RegExp('^validation-previews/registered/' + uuid + '/' + uuid + '/' + uuid + '[.]pdf$')
  const linkedOriginal = new RegExp('^registered/' + uuid + '/' + uuid + '/[1-9][0-9]*(?:/' + uuid + ')?$')
  const linkedGuest = new RegExp('^walk-in/' + uuid + '/' + uuid + '/[1-9][0-9]*(?:/' + uuid + ')?$')
  const linkedPreview = new RegExp('^validation-previews/registered/' + uuid + '/' + uuid + '(?:/' + uuid + ')?[.]pdf$')
  // A legacy candidate MUST carry an exact DB-issued submission identity.
  // Only the database may establish eligibility and authorize deletion.
  const legacy = value.source_type === 'legacy'
  const parts = typeof value.path === 'string' ? value.path.split('/') : []
  const exactPath = legacy && typeof value.path === 'string' &&
    (linkedOriginal.test(value.path) || linkedGuest.test(value.path) || linkedPreview.test(value.path)) &&
    parts[2] === value.submission_id
  const identifiers = legacy && ['execution_id', 'attempt_id', 'claim_id', 'object_id'].every(k => {
    const v = (value as Record<string, unknown>)[k]
    return typeof v === 'string' && identity.test(v)
  })
  const legacyIdentity = exactPath && identifiers && value.policy === 'eventual_observation' &&
    value.bucket === 'order-files' && typeof value.submission_id === 'string' && identity.test(value.submission_id) &&
    typeof value.storage_version === 'string' && !!value.storage_version.trim() && value.storage_version.length <= 128 &&
    Number.isSafeInteger(value.bytes) && (value.bytes as number) >= 0
  const handoff = value.source_type === 'managed_handoff'
  const handoffIdentity = handoff && typeof value.writer_attempt_id === 'string' && identity.test(value.writer_attempt_id)
    && value.handoff_source_queue === value.writer_attempt_id && value.attempt_id !== value.writer_attempt_id
    && typeof value.handoff_source_digest === 'string' && /^[0-9a-f]{64}$/.test(value.handoff_source_digest)
    && typeof value.submission_id === 'string' && identity.test(value.submission_id) && parts[2] === value.submission_id
    // Validate the original writer suffix on a copy, retaining the independent
    // successor queue/claim identity for dispatch and immutable result recording.
    && parseEventualClaim({ ...value, protocol: 2, attempt_id: value.writer_attempt_id })
  const managedIdentity = handoffIdentity || (value.source_type === undefined && parseEventualClaim({ ...value, protocol: 2 }))
  if (value.protocol !== 3 || typeof value.probe_only !== 'boolean' || typeof value.dispatch_before !== 'string'
    || !Number.isFinite(Date.parse(value.dispatch_before)) || !(legacyIdentity || managedIdentity)) {
    throw new Error('Invalid eventual retry authorization')
  }
  const claim = raw as RetryClaim
  if (!legacy && !original.test(claim.path) && !guest.test(claim.path) && !preview.test(claim.path)) {
    throw new Error('Unsupported retry cohort')
  }
  const evidence: RetryEvidence = { protocol: 3, physical_erasure: false, response: null, absent: false, absence_response: null }
  let outcome: Outcome = 'uncertain', deleted = 0
  const assertLive = () => {
    signal.throwIfAborted()
    if (Date.now() >= Date.parse(claim.dispatch_before)) throw new Error('Cleanup dispatch authorization expired')
  }
  try {
    assertLive()
    const current = await port.info(claim.path)
    assertLive()
    const actual = current.error ? null : catalogIdentity(current.data, claim.path, claim.object_id)
    if (!actual) {
      // Only the explicit authorized absence envelope is absence. Other info
      // failures are uncertainty and receive bounded backoff in the database.
      const absence = await port.absent(claim)
      evidence.absence_response = absence
      if (absence && (absence.http_status === 400 || absence.http_status === 404)
        && absence.status === 404 && absence.code === 'NoSuchKey') {
        assertLive()
        if (await port.dispatch(claim, false)) { evidence.absent = true; outcome = 'absent' }
        else outcome = 'protected'
      }
    } else if (claim.probe_only || actual.storage_version !== claim.storage_version || actual.bytes !== claim.bytes) {
      outcome = 'identity_mismatch'
    } else {
      if (!await port.dispatch(claim, true)) outcome = 'protected'
      else {
        assertLive()
        deleted = 1
        const result = await port.remove(claim)
        outcome = result.outcome
        evidence.response = result.response
        if (outcome === 'acknowledged') {
          outcome = 'uncertain'
          assertLive()
          const absence = await port.absent(claim)
          evidence.absence_response = absence
          evidence.absent = !!absence && (absence.http_status === 400 || absence.http_status === 404)
            && absence.status === 404 && absence.code === 'NoSuchKey'
          if (evidence.absent) outcome = 'acknowledged'
        }
      }
    }
  } catch {
    // The consumed permit remains durable. A dispatched uncertainty is review
    // work; backoff or rediscovery cannot authorize another destructive request.
    outcome = 'uncertain'
  }
  if (!await port.observe(claim, outcome, evidence)) throw new Error('Cleanup observation pending lease recovery')
  return { status: evidence.absent ? 'operationally_absent' : outcome === 'protected' ? 'protected' : deleted > 0 ? 'review' : 'retryable', objects: deleted }
}
