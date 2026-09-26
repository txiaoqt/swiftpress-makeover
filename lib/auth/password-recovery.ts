import 'server-only'

import { getSiteUrl } from '../supabase/config'
import { createClient } from '../supabase/server'

export async function sendPasswordResetInstructions(email: string) {
  const supabase = await createClient()
  const redirectTo = new URL('/auth/recovery', getSiteUrl()).toString()

  const { error } = await supabase.auth.resetPasswordForEmail(email, { redirectTo })

  return { error }
}
