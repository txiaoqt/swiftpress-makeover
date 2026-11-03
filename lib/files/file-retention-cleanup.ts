import { catalogIdentity, type CatalogObject } from './abandoned-draft-storage-discovery'
import type { RemovalResult } from './abandoned-draft-eventual-cleanup'

export type RetentionClaim = CatalogObject & {
  protocol: 1; cohort: 'retention'; bucket: 'order-files'; submission_id: string
  order_id: string | null; claim_id: string; dispatch_before: string
}
export type RetentionEvidence = {
  physical_erasure: false; response: unknown; absent: boolean; absence_response: unknown
}
type Outcome = RemovalResult['outcome'] | 'protected'
export interface RetentionCleanupPort {
  available(): Promise<boolean>
  claim(): Promise<unknown>
  info(path: string): Promise<{ data: unknown; error: unknown }>
  dispatch(claim: RetentionClaim): Promise<boolean>
  remove(claim: RetentionClaim): Promise<RemovalResult>
  absent(claim: RetentionClaim): Promise<{ http_status: number; status: number; code: string } | null>
  record(claim: RetentionClaim, outcome: Outcome, evidence: RetentionEvidence): Promise<boolean>
}

const uuid = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
const id = new RegExp(`^${uuid}$`)
export function parseRetentionClaim(value: unknown): RetentionClaim | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const r = value as Record<string, unknown>
  if (Object.keys(r).sort().join(',') !== 'bucket,bytes,claim_id,cohort,dispatch_before,object_id,order_id,path,protocol,storage_version,submission_id'
    || r.protocol !== 1 || r.cohort !== 'retention' || r.bucket !== 'order-files'
    || !['claim_id', 'submission_id', 'object_id'].every(k => typeof r[k] === 'string' && id.test(r[k] as string))
    || !(r.order_id === null || typeof r.order_id === 'string' && id.test(r.order_id))
    || typeof r.path !== 'string' || typeof r.storage_version !== 'string' || !r.storage_version.trim()
    || r.storage_version.length > 128 || !Number.isSafeInteger(r.bytes) || (r.bytes as number) < 0
    || typeof r.dispatch_before !== 'string' || !Number.isFinite(Date.parse(r.dispatch_before))) return null
  // The SQL ledger proves exact ownership; this parser independently bounds
  // namespaces and binds each path to the issued submission/order identity.
  const original = new RegExp(`^(registered|walk-in|manual)/${uuid}/${r.submission_id}/[1-9][0-9]*(/${uuid})?$`)
  const preview = new RegExp(`^validation-previews/registered/${r.submission_id}/${uuid}(/${uuid})?[.]pdf$`)
  const revision = r.order_id !== null && new RegExp(`^tarpaulin-revisions/${r.order_id}/${uuid}[.](pdf|png|jpg|jpeg)$`).test(r.path)
  if (!original.test(r.path) && !preview.test(r.path) && !revision) return null
  return r as RetentionClaim
}

/** One immutable, one-shot claim per invocation. Lost/ambiguous requests are
 * review work. This executor never retries DELETE, including after a 404. */
export async function executeFileRetentionCleanup(port: RetentionCleanupPort, signal: AbortSignal) {
  signal.throwIfAborted()
  if (!await port.available()) return { status: 'unavailable', objects: 0 }
  signal.throwIfAborted()
  const raw = await port.claim()
  if (raw === null) return { status: 'idle', objects: 0 }
  const claim = parseRetentionClaim(raw)
  if (!claim) throw new Error('Invalid file retention claim')
  const evidence: RetentionEvidence = { physical_erasure: false, response: null, absent: false, absence_response: null }
  let outcome: Outcome = 'uncertain', objects = 0
  const live = () => {
    signal.throwIfAborted()
    if (Date.now() >= Date.parse(claim.dispatch_before)) throw new Error('Retention claim expired')
  }
  try {
    live()
    const info = await port.info(claim.path)
    live()
    const actual = !info.error && catalogIdentity(info.data, claim.path, claim.object_id)
    if (!actual || actual.storage_version !== claim.storage_version || actual.bytes !== claim.bytes) {
      outcome = 'identity_mismatch'
    } else if (!await port.dispatch(claim)) {
      outcome = 'protected'
    } else {
      live()
      objects = 1
      const removed = await port.remove(claim)
      outcome = removed.outcome
      evidence.response = removed.response
      if (outcome === 'acknowledged') {
        outcome = 'uncertain'
        live()
        const absent = await port.absent(claim)
        evidence.absence_response = absent
        evidence.absent = !!absent && [400, 404].includes(absent.http_status) && absent.status === 404 && absent.code === 'NoSuchKey'
        if (evidence.absent) outcome = 'acknowledged'
      }
    }
  } catch { outcome = 'uncertain' }
  // Recorder uses a separate bounded client, even if the request timed out.
  if (!await port.record(claim, outcome, evidence)) throw new Error('Retention observation requires recovery')
  return { status: evidence.absent ? 'operationally_absent' : 'review', objects }
}

export function parseRetentionCoordination(value: unknown): boolean {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false
  const r = value as Record<string, unknown>
  return Object.keys(r).sort().join(',') === 'expired,observed,protocol,state' && r.protocol === 1
    && ['disabled', 'observed'].includes(String(r.state)) && typeof r.state === 'string'
    && ['expired', 'observed'].every(k => Number.isInteger(r[k]) && (r[k] as number) >= 0 && (r[k] as number) <= 10)
}
