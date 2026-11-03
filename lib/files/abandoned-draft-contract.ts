import { parseCleanupBatch, type CleanupBatch, type CleanupClaim } from './lifecycle-core'
import { matchesDraftObject } from './draft-object-identity'

export const ABANDONED_DRAFT_LIMITS = {
  files: 10,
  objects: 20,
  durationMs: 45_000,
  attempts: 3,
} as const

export type AbandonedDraftLimits = { files: number; objects: number; durationMs: number }

/** These are execution bounds, never client-owned abandonment or retention policy. */
export function readAbandonedDraftLimits(env: Record<string, string | undefined>): AbandonedDraftLimits | null {
  const maximums = env.NODE_ENV === 'production'
    ? { files: 1, objects: 1, durationMs: 30_000 }
    : ABANDONED_DRAFT_LIMITS
  function bound(name: string, maximum: number) {
    const raw = env[name]
    if (raw === undefined) return maximum
    if (!/^[1-9][0-9]*$/.test(raw)) return null
    const value = Number(raw)
    return Number.isSafeInteger(value) && value <= maximum ? value : null
  }
  const files = bound('SWIFTPRESS_ABANDONED_DRAFT_FILE_LIMIT', maximums.files)
  const objects = bound('SWIFTPRESS_ABANDONED_DRAFT_OBJECT_LIMIT', maximums.objects)
  const durationMs = bound('SWIFTPRESS_ABANDONED_DRAFT_DURATION_MS', maximums.durationMs)
  return files === null || objects === null || durationMs === null ? null : { files, objects, durationMs }
}

/** Reuse the existing executor's identity/lease parser without admitting its
 * completed-order, historical, or revision cleanup scopes. Only the separately
 * reviewed abandonment RPCs may produce this transport contract. A closed
 * fence assertion must be backed by durable writer proof in those RPCs.
 * CP03A validates per-attempt suffixes against durable evidence identities and
 * separately identifies orphan work. Unknown identities/scopes fail closed.
 */
export function parseAbandonedDraftBatch(value: unknown, limits: AbandonedDraftLimits): CleanupBatch | null {
  // Validate the frozen transport fields with its legacy parser, substituting
  // only a physical suffix proven to equal this object's durable evidence ID.
  // Return the ORIGINAL physical identities; never send normalized aliases to
  // Storage. The CP03A executor below rechecks those originals independently.
  let normalized: unknown
  try {
    const json = JSON.stringify(value)
    if (!json || new TextEncoder().encode(json).byteLength > 64 * 1024) return null
    normalized = JSON.parse(json)
    const raw = normalized as CleanupBatch
    if (!Array.isArray(raw.claims)) return null
    for (const claim of raw.claims as (CleanupClaim & { resource_kind?: string })[]) {
      const original = claim.customer_id
        ? `registered/${claim.customer_id}/${claim.submission_id}/${claim.file_sequence}`
        : `walk-in/${claim.guest_session_id}/${claim.submission_id}/${claim.file_sequence}`
      const preview = `validation-previews/registered/${claim.submission_id}/${claim.file_id}.pdf`
      if (!Array.isArray(claim.objects)) return null
      const kind = claim.resource_kind
      if (kind !== undefined && !['file', 'orphan_original', 'orphan_preview'].includes(kind)) return null
      delete claim.resource_kind
      if (kind === 'orphan_preview' || kind === 'orphan_original') {
        if (claim.objects.length !== 1) return null
        const object = claim.objects[0]
        const role = kind === 'orphan_preview' ? 'preview' : 'original'
        const legacy = kind === 'orphan_preview' ? preview : original
        if (object.roles?.length !== 1 || object.roles[0] !== role || object.path === legacy ||
          !matchesDraftObject(object.path, legacy, object.evidence_id) ||
          (kind === 'orphan_original' && claim.file_id !== object.evidence_id)) return null
        // Validate common transport/authorization fields using the original
        // parser, without requiring an orphan preview to own an original.
        // Only the normalized copy changes. Actual path/role remain immutable
        // in the returned manifest and the destructive executor's recheck.
        object.path = original
        object.roles = ['original']
      }
      const normalizedPaths = new Map<string, string>()
      for (const object of claim.objects) {
        if (!('storage_version' in object) || (object.storage_version !== null &&
          (typeof object.storage_version !== 'string' || !object.storage_version.length || object.storage_version.length > 128))) return null
        // The frozen legacy parser has no version field. Strip it only from
        // this validation copy; retain it in the returned immutable manifest.
        delete (object as typeof object & { storage_version?: unknown }).storage_version
        const physical = object.path
        if (matchesDraftObject(object.path, original, object.evidence_id)) object.path = original
        else if (matchesDraftObject(object.path, preview, object.evidence_id)) object.path = preview
        if (normalizedPaths.has(object.path) && normalizedPaths.get(object.path) !== physical) return null
        normalizedPaths.set(object.path, physical)
      }
    }
  } catch { return null }
  const batch = parseCleanupBatch(normalized)
  if (!batch || batch.claims.length > limits.files) return null
  let objects = 0
  for (const claim of batch.claims) {
    objects += claim.objects.length
    if (objects > limits.objects || claim.reason !== 'terminal' || claim.order_id !== null ||
      claim.cohort !== 'new' || claim.historical_approval_digest !== null ||
      claim.objects.length > 2 || claim.objects.some((object) => object.roles.includes('revision'))) return null
  }
  return value as CleanupBatch
}

export function parseAbandonedDraftCoordination(value: unknown): { protocol: 1; ready: boolean } | null {
  if (!value || typeof value !== 'object' || Array.isArray(value) ||
    Object.keys(value).sort().join(',') !== 'protocol,ready') return null
  const row = value as Record<string, unknown>
  return row.protocol === 1 && typeof row.ready === 'boolean' ? { protocol: 1, ready: row.ready } : null
}
