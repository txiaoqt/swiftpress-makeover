import 'server-only'

import type { SupabaseClient } from '@supabase/supabase-js'
import { createAdminClient } from '../supabase/admin'
import { normalizeRegisteredCustomerSubmissionId } from './registered-customer-submission'

export type ActiveOrderCancellationStatus = 'accepted' | 'already_canceled' | 'protected' | 'unavailable'

function logicalClosure(value: unknown): boolean {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false
  const r = value as Record<string, unknown>
  return Object.keys(r).sort().join(',') === 'cleanup_pending,cleanup_ready,logical_closed,objects,physical_deleted,protocol'
    && r.protocol === 1 && r.logical_closed === true && r.cleanup_pending === true
    && r.cleanup_ready === false && r.physical_deleted === false && Array.isArray(r.objects) && r.objects.length === 0
}

/** Status describes durable cancellation acceptance, never physical deletion.
 * Missing finalization contracts leave retained metadata pending qualification;
 * application-first installation never falls back to legacy deletion RPCs.
 */
export async function requestRegisteredCustomerActiveOrderCancellation(
  supabase: SupabaseClient, submissionId: unknown,
): Promise<ActiveOrderCancellationStatus> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!normalized) return 'unavailable'
  try {
    const current = await supabase.rpc('request_customer_order_cancellation', { p_submission_id: normalized }).abortSignal(AbortSignal.timeout(5_000))
    if (!current.error) return ['accepted', 'already_canceled', 'protected'].includes(current.data) ? current.data : 'unavailable'
    if (!['PGRST202', '42883'].includes(current.error.code ?? '')) return 'unavailable'
  } catch { return 'unavailable' }
  let result
  try { result = await supabase.rpc('cancel_registered_draft_for_exit', { p_submission_id: normalized }) }
  catch { return 'unavailable' }
  if (result.error || !['accepted', 'already_canceled', 'protected'].includes(result.data)) return 'unavailable'
  const status = result.data as Exclude<ActiveOrderCancellationStatus, 'unavailable'>
  if (status === 'protected') return status
  const operation = 'finalize_registered_customer_cancellation_retention'
  try {
    const closure = await createAdminClient().rpc(operation, { p_submission_id: normalized })
    if (closure.error || !logicalClosure(closure.data)) {
      console.error('Draft cancellation metadata closure remains pending', { operation, code: closure.error?.code ?? 'invalid_contract' })
    }
  } catch {
    console.error('Draft cancellation metadata closure remains pending', { operation, code: 'transport_unavailable' })
  }
  return status
}
