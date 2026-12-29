'use server'
import { finishingSaveError } from '../../lib/order/finishing-semantics'

import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { requireBranchAdmin } from '../../lib/auth/branch-admin'
import { readGuestCredentials } from '../../lib/auth/guest-session'
import { createAdminClient } from '../../lib/supabase/admin'
import { parsePendingDocumentPreferences, preferenceSelectionKey, validPreferenceSelection } from '../../lib/order/pending-document-preferences'
import type { UnifiedPreferences } from '../../lib/order/unified-order-state'

export async function savePendingDocumentPreferences(actor: 'registered' | 'guest' | 'manual', id: string, service: string, branch: string, revision: string, preferences: UnifiedPreferences) {
  if (!['registered', 'guest', 'manual'].includes(actor) || !/^[0-9a-f-]{36}$/i.test(id) || !['bw_print', 'colored_print', 'book_binding'].includes(service) || !validPreferenceSelection(service, preferences))
    return { ok: false as const, message: 'Select valid print preferences before saving.' }
  let client
  const args: Record<string, unknown> = { p_submission_id: id, p_preferences: preferences, p_expected_revision: revision }
  if (actor === 'guest') {
    const credentials = await readGuestCredentials()
    if (!credentials) return { ok: false as const, message: 'Your Guest session has ended. Scan the branch QR code again.' }
    client = createAdminClient()
    args.p_session_id = credentials.sessionId; args.p_access_token = credentials.token
  } else if (actor === 'manual') client = (await requireBranchAdmin()).supabase
  else client = (await requireRegisteredCustomer()).supabase
  const { data, error } = await client.rpc(`${actor}_document_preferences`, args)
  const stockMessage = finishingSaveError(error?.message)
  if (stockMessage) return { ok: false as const, message: stockMessage }
  if (error) return { ok: false as const, message: error.code === 'PT409'
    ? 'This draft changed in another tab or device. Refresh the order and review your preferences before saving again.'
    : ['PGRST202', '42883'].includes(error.code ?? '') ? 'Saving preferences is temporarily unavailable. Your selections are retained.'
    : 'Print preferences could not be saved. Review availability and try again.' }
  const value = parsePendingDocumentPreferences(data, id, service, branch)
  return value && preferenceSelectionKey(service, value.preferences) === preferenceSelectionKey(service, preferences)
    ? { ok: true as const, value } : { ok: false as const, message: 'The saved preferences could not be verified. Refresh the order before continuing.' }
}
