import { cache } from 'react'
import { redirect } from 'next/navigation'

import { createClient } from '../supabase/server'

// Cache only within one React server request; never share positive authority across requests.
export const requireSuperAdmin = cache(async () => {
  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError && (claimsError.status === 0 || (claimsError.status ?? 0) >= 500 || claimsError.name === 'AuthRetryableFetchError')) {
    throw new Error('Session verification is temporarily unavailable. Please retry.')
  }
  if (claimsError || !claims?.claims?.sub) redirect('/login')

  const { data: role, error } = await supabase.rpc('current_user_role')
  if (error) throw new Error('Super Admin access could not be checked. Please retry when the service is available.')
  if (role !== 'super_admin') redirect('/auth/error')
  return { supabase, profileId: claims.claims.sub.toLowerCase() }
})
