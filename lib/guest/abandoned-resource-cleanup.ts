import 'server-only'

export type GuestCleanupResult = { claimed: number; finalized: number; retryable: number }

/** Legacy path-only Guest cleanup is unavailable regardless of feature flags.
 * Files, object pointers and unresolved capability evidence remain durable for
 * the existing trusted exact-version retention authority. No claim or metadata
 * finalizer is run, and zero finalized objects does not assert physical absence.
 */
export async function cleanupGuestAbandonedResources(limit = 25): Promise<GuestCleanupResult> {
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) throw new Error('Guest cleanup batch size is invalid.')
  return { claimed: 0, finalized: 0, retryable: 0 }
}
