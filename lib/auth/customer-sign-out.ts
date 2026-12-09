'use server'

import { redirect, unstable_rethrow } from 'next/navigation'
import type { SignOutResult } from './sign-out-result'
import { clearCustomerTransientSessionState } from './customer-session-state'
import { createClient } from '../supabase/server'
import { requestRegisteredCustomerActiveOrderCancellation } from '../order/registered-customer-active-order-cancellation'
import { cancelRegisteredCustomerDraftsForLogout, LogoutCancellationError } from '../order/registered-customer-logout-cancellation'

export async function signOutRegisteredCustomerAction(formData: FormData): Promise<SignOutResult> {
 try {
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
    return { message: 'SwiftPress could not sign you out. Please try again.' }
  }

  await clearCustomerTransientSessionState()
 } catch (error) {
   unstable_rethrow(error)
   if (error instanceof LogoutCancellationError) return { message: error.message, signInAgain: error.signInAgain }
   return { message: 'Sign-out could not be confirmed. Please try again.' }
 }
 redirect('/login')
}
