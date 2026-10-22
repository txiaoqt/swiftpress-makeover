'use server'

import { redirect } from 'next/navigation'
import { clearCustomerTransientSessionState } from './customer-session-state'
import { createClient } from '../supabase/server'
import { requestRegisteredCustomerActiveOrderCancellation } from '../order/registered-customer-active-order-cancellation'
import { cancelRegisteredCustomerDraftsForLogout } from '../order/registered-customer-logout-cancellation'

export async function signOutRegisteredCustomerAction(formData: FormData) {
  const supabase = await createClient()

  const lifecycleEnabled = process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED === 'true'
  if (lifecycleEnabled) {
    // This separately reviewed RPC must exist before activation. Failure keeps
    // authentication intact for retry; there is no hidden-field-only fallback.
    await cancelRegisteredCustomerDraftsForLogout(supabase)
  }

  const activeSubmissionId = formData.get('activeSubmissionId')
  if (!lifecycleEnabled && activeSubmissionId) {
    try {
      await requestRegisteredCustomerActiveOrderCancellation(supabase, activeSubmissionId)
    } catch (error) {
      console.error('Active-order cancellation could not finish before sign-out', error)
    }
  }

  const { error } = await supabase.auth.signOut({
    scope: 'local',
  })

  if (error) {
    throw new Error(
      'SwiftPress could not sign you out. Please try again.',
    )
  }

  await clearCustomerTransientSessionState()

  redirect('/login')
}
