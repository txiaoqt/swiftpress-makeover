'use server'

import { redirect } from 'next/navigation'
import { clearCustomerTransientSessionState } from './customer-session-state'
import { createClient } from '../supabase/server'
import { requestRegisteredCustomerActiveOrderCancellation } from '../order/registered-customer-active-order-cancellation'

export async function signOutRegisteredCustomerAction(formData: FormData) {
  const supabase = await createClient()

  const activeSubmissionId = formData.get('activeSubmissionId')
  if (activeSubmissionId) {
    try {
      await requestRegisteredCustomerActiveOrderCancellation(supabase, activeSubmissionId)
    } catch (error) {
      console.error('Active-order cancellation could not finish before sign-out', error)
    }
  }

  await clearCustomerTransientSessionState()

  const { error } = await supabase.auth.signOut({
    scope: 'local',
  })

  if (error) {
    throw new Error(
      'SwiftPress could not sign you out. Please try again.',
    )
  }

  redirect('/login')
}
