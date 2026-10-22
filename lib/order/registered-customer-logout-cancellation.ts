import 'server-only'
import type { SupabaseClient } from '@supabase/supabase-js'

export type LogoutDraftCancellation = {
  accepted: number
  already_canceled: number
  protected: number
}

/** The database derives customer identity. Neither form fields nor browser-owned
 * lists determine which drafts are selected. This adapter installs no RPC/grant
 * and never calls legacy physical-deletion finalizers.
 */
export async function cancelRegisteredCustomerDraftsForLogout(supabase: SupabaseClient): Promise<LogoutDraftCancellation> {
  const totals: LogoutDraftCancellation = { accepted: 0, already_canceled: 0, protected: 0 }
  const signal = AbortSignal.timeout(15_000)
  for (let batch = 0; batch < 3; batch++) {
    let response
    try {
      response = await supabase.rpc('cancel_registered_customer_drafts_for_logout', {
        p_limit: 10,
      }).abortSignal(AbortSignal.any([signal, AbortSignal.timeout(5_000)]))
    } catch {
      throw new Error('SwiftPress could not safely finish draft cancellation before sign-out. Please try again.')
    }
    const { data, error } = response
    if (error || !data || typeof data !== 'object' || Array.isArray(data) ||
      Object.keys(data).sort().join(',') !== 'accepted,already_canceled,protected,protocol,remaining' ||
      data.protocol !== 1 || typeof data.remaining !== 'boolean' ||
      ![data.accepted, data.already_canceled, data.protected].every((value) =>
        Number.isSafeInteger(value) && value >= 0 && value <= 10) ||
      data.accepted + data.already_canceled + data.protected > 10) {
      throw new Error('SwiftPress could not safely finish draft cancellation before sign-out. Please try again.')
    }
    totals.accepted += data.accepted
    totals.already_canceled += data.already_canceled
    totals.protected += data.protected
    if (!data.remaining) return totals
    if (data.accepted + data.already_canceled === 0) break
  }
  throw new Error('SwiftPress still has unfinished draft cancellation work. Please try signing out again.')
}
