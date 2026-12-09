import 'server-only'
import { redirect, unstable_rethrow } from 'next/navigation'
import { createClient } from '../supabase/server'
import type { SignOutResult } from './sign-out-result'

export async function signOutStaff(): Promise<SignOutResult> {
  try {
    const supabase = await createClient()
    const { error } = await supabase.auth.signOut({ scope: 'local' })
    if (error) return { message: 'SwiftPress could not sign you out. Please try again.' }
  } catch (error) {
    unstable_rethrow(error)
    return { message: 'Sign-out could not be confirmed. Please try again.' }
  }
  redirect('/login')
}
