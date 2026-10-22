import 'server-only'
import { createAdminClient } from '../supabase/admin'

/** Additional exclusion for existing explicit-removal/recovery paths only.
 * A false result never authorizes CP03A automatic deletion. Its claims still
 * require the separately reviewed physical fence and remain disabled.
 */
export async function retainDraftFileForUnresolvedWrites(
  submissionId: string, fileId: string, objectPaths: readonly (string | null)[] = [],
) {
  // Existing managed identities survive feature rollback. Flags cannot turn
  // their durable unresolved writes into legacy deletion authority.
  const managedIdentity = objectPaths.some((path) => typeof path === 'string' && (
    /^(registered|walk-in|manual)\/[^/]+\/[^/]+\/[1-9][0-9]*\/[^/]+$/.test(path) ||
    /^validation-previews\/registered\/[^/]+\/[^/]+\/[^/]+\.pdf$/.test(path)
  ))
  if (process.env.SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED !== 'true' &&
      process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED !== 'true' &&
      process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED !== 'true' && !managedIdentity) return false
  try {
    const result = await createAdminClient().rpc('has_unresolved_draft_writes', {
      p_submission_id: submissionId, p_file_id: fileId,
    }).abortSignal(AbortSignal.timeout(5_000))
    return Boolean(result.error) || result.data !== false
  } catch { return true }
}
