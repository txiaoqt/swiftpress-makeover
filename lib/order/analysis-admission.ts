import 'server-only'

import { createAdminClient } from '../supabase/admin'
import { reportRpcFailure } from '../backend/rpc-failure'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

/**
 * Call only with file IDs from a freshly authorized, validated draft projection.
 * Persist request intent through the same idempotent RPCs used by the analyzer;
 * a sleeping/unreachable analyzer must not erase the request. Each RPC retains
 * its database eligibility checks and advisory file-identity fence. No retries:
 * an uncertain reply is reconciled by the next authorized draft read.
 */
export async function admitAnalysisFiles(
  audience: 'registered' | 'guest',
  fileIds: readonly string[],
): Promise<boolean> {
  if (fileIds.length === 0) return true
  if (fileIds.some(id => !uuid.test(id)) || new Set(fileIds).size !== fileIds.length) return false
  const operation = audience === 'registered'
    ? 'queue_registered_customer_file_analysis' : 'queue_guest_file_analysis'
  try {
    const admin = createAdminClient()
    // Admissions share a parent. Bound contention instead of fan-out per file.
    for (const fileId of fileIds) {
      const { data, error } = await admin.rpc(operation, { p_file_id: fileId })
      if (error) { reportRpcFailure(operation, error); return false }
      if (typeof data !== 'string' || !uuid.test(data)) {
        reportRpcFailure(operation, null)
        return false
      }
    }
    return true
  } catch (error) {
    reportRpcFailure(operation, error)
    return false
  }
}
