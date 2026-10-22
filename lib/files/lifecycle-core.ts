/** Dormant CP-03 executor. The database port must establish all deletion authority.
 * No eligibility is inferred from browser activity, filenames, or application time.
 */
export const CLEANUP_LIMITS = {
  files: 10,
  objects: 40,
  manifestBytes: 64 * 1024,
  durationMs: 45_000,
} as const

export type CleanupMode = 'event' | 'due' | 'recovery'
export type CleanupObject = {
  bucket: 'order-files'
  path: string
  object_id: string | null
  evidence_id: string
  roles: ('original' | 'canonical' | 'preview' | 'revision')[]
}
export type CleanupClaim = {
  file_id: string
  submission_id: string
  order_id: string | null
  customer_id: string | null
  guest_session_id: string | null
  file_sequence: number
  claim_id: string
  manifest_digest: string
  database_now: string
  lease_until: string
  due_at: string
  reason: 'completed' | 'terminal'
  cohort: 'new' | 'historical'
  historical_approval_digest: string | null
  writer_fence: 'closed'
  protection_check: 'clear'
  objects: CleanupObject[]
}

export type CleanupBatch = {
  protocol: 1
  execution_id: string
  claims: CleanupClaim[]
}

export interface CleanupPort {
  // Claims must durably fence one global executor and every returned file.
  // Recovery uses the SAME eligibility path, with a DB-owned five-hour gate.
  claim(mode: CleanupMode, signal: AbortSignal): Promise<unknown>
  // One bounded RPC immediately before Storage; must recheck immutable identity,
  // active writers, financial protection, leases, and exact historical approval.
  recheck(batch: CleanupBatch, signal: AbortSignal): Promise<unknown>
  remove(paths: string[], signal: AbortSignal): Promise<boolean>
  absent(path: string, signal: AbortSignal): Promise<boolean>
  // Requires trustworthy absence plus the durable byte-write fence. PostgreSQL
  // metadata absence alone cannot establish physical deletion.
  finalize(batch: CleanupBatch, signal: AbortSignal): Promise<boolean>
  // Must persist bounded backoff; release is never proof of physical deletion.
  retry(batch: CleanupBatch, signal: AbortSignal): Promise<void>
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const digest = /^[0-9a-f]{64}$/
const roles = new Set(['original', 'canonical', 'preview', 'revision'])
function record(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
}
function validUuid(value: unknown): value is string {
  return typeof value === 'string' && uuid.test(value)
}
function instant(value: unknown): value is string {
  return typeof value === 'string' && value.length <= 40 && /(?:Z|[+-]\d\d:\d\d)$/.test(value) && Number.isFinite(Date.parse(value))
}

const claimKeys = new Set(['file_id', 'submission_id', 'order_id', 'customer_id', 'guest_session_id',
  'file_sequence', 'claim_id', 'manifest_digest', 'database_now', 'lease_until', 'due_at', 'reason',
  'cohort', 'historical_approval_digest', 'writer_fence', 'protection_check', 'objects'])

export function parseCleanupBatch(value: unknown): CleanupBatch | null {
  if (!record(value) || Object.keys(value).sort().join(',') !== 'claims,execution_id,protocol' ||
      value.protocol !== 1 || !validUuid(value.execution_id) ||
      !Array.isArray(value.claims) || value.claims.length > CLEANUP_LIMITS.files) return null
  const files = new Set<string>()
  const owners = new Map<string, string>()
  const identities = new Map<string, string>()
  let objectCount = 0
  for (const claim of value.claims) {
    if (!record(claim) || Object.keys(claim).some((key) => !claimKeys.has(key)) ||
        !validUuid(claim.file_id) || files.has(claim.file_id) ||
        !validUuid(claim.submission_id) || !validUuid(claim.claim_id) ||
        (claim.order_id !== null && !validUuid(claim.order_id)) ||
        !Number.isSafeInteger(claim.file_sequence) || Number(claim.file_sequence) < 1 ||
        typeof claim.manifest_digest !== 'string' || !digest.test(claim.manifest_digest) ||
        !instant(claim.database_now) || !instant(claim.due_at) || !instant(claim.lease_until) ||
        Date.parse(claim.lease_until) - Date.parse(claim.database_now) < 60_000 ||
        Date.parse(claim.due_at) > Date.parse(claim.database_now) ||
        claim.writer_fence !== 'closed' || claim.protection_check !== 'clear' ||
        !['completed', 'terminal'].includes(String(claim.reason)) ||
        !['new', 'historical'].includes(String(claim.cohort)) ||
        !Array.isArray(claim.objects) || claim.objects.length < 1 || claim.objects.length > CLEANUP_LIMITS.objects) return null
    if (claim.reason === 'completed' && !validUuid(claim.order_id)) return null
    if (claim.reason === 'terminal' && claim.order_id !== null) return null
    if (claim.cohort === 'historical' ?
      claim.historical_approval_digest !== claim.manifest_digest :
      claim.historical_approval_digest !== null) return null
    const registered = validUuid(claim.customer_id) && claim.guest_session_id === null
    const guest = validUuid(claim.guest_session_id) && claim.customer_id === null
    if (!registered && !guest) return null
    files.add(claim.file_id)
    const original = registered
      ? `registered/${claim.customer_id}/${claim.submission_id}/${claim.file_sequence}`
      : `walk-in/${claim.guest_session_id}/${claim.submission_id}/${claim.file_sequence}`
    const preview = `validation-previews/registered/${claim.submission_id}/${claim.file_id}.pdf`
    const local = new Map<string, string>()
    let hasOriginal = false
    for (const object of claim.objects) {
      if (++objectCount > CLEANUP_LIMITS.objects || !record(object) ||
          Object.keys(object).sort().join(',') !== 'bucket,evidence_id,object_id,path,roles' ||
          object.bucket !== 'order-files' || typeof object.path !== 'string' ||
          object.path.length > 1024 || /[\x00-\x1f\\]/.test(object.path) ||
          object.path.split('/').some((segment) => !segment || segment === '.' || segment === '..') ||
          (object.object_id !== null && !validUuid(object.object_id)) ||
          !validUuid(object.evidence_id) || !Array.isArray(object.roles) || !object.roles.length || object.roles.length > 4 ||
          object.roles.some((role) => typeof role !== 'string' || !roles.has(role))) return null
      const revision = object.roles.includes('revision')
      if (revision) {
        // The prefix is a boundary check, not ownership proof. evidence_id must
        // name durable revision provenance validated by the database recheck.
        if (!registered || !validUuid(claim.order_id) || object.roles.some((role) => role !== 'revision') ||
            !object.path.startsWith(`tarpaulin-revisions/${claim.order_id}/`)) return null
      } else if (object.path !== original && object.path !== preview) return null
      if (object.roles.includes('original') && object.path !== original) return null
      if (object.roles.includes('original')) hasOriginal = true
      if (object.roles.includes('preview') && object.path !== preview) return null
      const signature = `${object.object_id}:${object.evidence_id}`
      if ((owners.has(object.path) && owners.get(object.path) !== claim.file_id) ||
          (local.has(object.path) && local.get(object.path) !== signature)) return null
      if (typeof object.object_id === 'string' && identities.has(object.object_id) &&
          identities.get(object.object_id) !== object.path) return null
      if (typeof object.object_id === 'string') identities.set(object.object_id, object.path)
      owners.set(object.path, claim.file_id)
      local.set(object.path, signature)
    }
    if (!hasOriginal) return null
  }
  if (new TextEncoder().encode(JSON.stringify(value)).byteLength > CLEANUP_LIMITS.manifestBytes) return null
  return value as CleanupBatch
}

function sameManifest(left: CleanupBatch, right: CleanupBatch) {
  return left.execution_id === right.execution_id && left.claims.length === right.claims.length &&
    left.claims.every((claim, index) => {
      const other = right.claims[index]
      return Date.parse(other.database_now) >= Date.parse(claim.database_now) &&
        other.writer_fence === 'closed' && other.protection_check === 'clear' &&
        claim.file_id === other.file_id && claim.claim_id === other.claim_id &&
        claim.submission_id === other.submission_id && claim.order_id === other.order_id &&
        claim.customer_id === other.customer_id && claim.guest_session_id === other.guest_session_id &&
        claim.file_sequence === other.file_sequence && claim.reason === other.reason &&
        claim.cohort === other.cohort && claim.due_at === other.due_at &&
        claim.manifest_digest === other.manifest_digest &&
        claim.historical_approval_digest === other.historical_approval_digest &&
        JSON.stringify(claim.objects) === JSON.stringify(other.objects)
    })
}

export type CleanupResult = { status: 'idle' | 'finalized' | 'retryable' | 'unavailable'; files: number; objects: number; retry_registration?: 'registered' | 'lease_recovery_required' }

export async function executeFileCleanup(port: CleanupPort, mode: CleanupMode): Promise<CleanupResult> {
  const started = performance.now()
  const signal = AbortSignal.timeout(CLEANUP_LIMITS.durationMs)
  let batch: CleanupBatch | null = null
  try {
    batch = parseCleanupBatch(await port.claim(mode, signal))
    if (!batch) return { status: 'unavailable', files: 0, objects: 0 }
    if (!batch.claims.length) return { status: 'idle', files: 0, objects: 0 }
    const checked = parseCleanupBatch(await port.recheck(batch, signal))
    // parseCleanupBatch freshly validates DB time, due state, lease, fence and protections.
    // Charge the entire elapsed invocation to the refreshed lease conservatively.
    if (!checked || !sameManifest(batch, checked) || checked.claims.some((claim) =>
      Date.parse(claim.lease_until) - Date.parse(claim.database_now) <
        60_000 + performance.now() - started)) throw new Error('Cleanup authority changed')
    signal.throwIfAborted()
    batch = checked
    const objects = new Map<string, CleanupObject>()
    for (const claim of batch.claims) for (const object of claim.objects) objects.set(object.path, object)
    // An object already missing at claim time must never be sent to remove:
    // a subsequent arrival would be a different, unapproved physical identity.
    const paths = [...objects.values()].filter((object) => object.object_id !== null).map((object) => object.path)
    if (paths.length && !await port.remove(paths, signal)) throw new Error('Storage deletion pending')
    for (const object of objects.values()) {
      signal.throwIfAborted()
      if (!await port.absent(object.path, signal)) throw new Error('Physical absence unconfirmed')
    }
    if (!await port.finalize(batch, signal)) throw new Error('Finalization pending')
    return { status: 'finalized', files: batch.claims.length, objects: objects.size }
  } catch {
    let retryRegistration: 'registered' | 'lease_recovery_required' | undefined
    if (batch?.claims.length) {
      // One bounded attempt to register retry. If unavailable, the original
      // durable lease must expire and remain recoverable; never clear locally.
      try {
        await port.retry(batch, AbortSignal.timeout(5_000))
        retryRegistration = 'registered'
      } catch { retryRegistration = 'lease_recovery_required' }
    }
    return { status: 'retryable', files: batch?.claims.length ?? 0, objects: 0,
      ...(retryRegistration ? { retry_registration: retryRegistration } : {}) }
  }
}
