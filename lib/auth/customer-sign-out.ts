'use server'

import { redirect } from 'next/navigation'
import { clearCustomerTransientSessionState } from './customer-session-state'
import { createClient } from '../supabase/server'

export async function signOutRegisteredCustomerAction() {
  const supabase = await createClient()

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