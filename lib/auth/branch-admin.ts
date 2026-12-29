import { cache } from 'react'
import { redirect } from 'next/navigation'

import { createClient } from '../supabase/server'

// Transient database failures are not authorization decisions. Never grant access
// unless both protected identity checks succeed.
// Cache only within one React server request; never share positive authority across requests.
export const requireBranchAdmin = cache(async () => {
  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError && (claimsError.status === 0 || (claimsError.status ?? 0) >= 500 || claimsError.name === 'AuthRetryableFetchError')) {
    throw new Error('Session verification is temporarily unavailable. Please retry.')
  }
  if (claimsError || !claims?.claims?.sub) redirect('/login')

  const [{ data: role, error: roleError }, { data: branchId, error: branchError }] = await Promise.all([
    supabase.rpc('current_user_role'),
    supabase.rpc('current_branch_id'),
  ])

  if (roleError || branchError) {
    throw new Error('Branch access could not be checked. Please retry when the service is available.')
  }
  if (role !== 'branch_admin' || typeof branchId !== 'string') {
    redirect('/auth/error')
  }

  return { supabase, branchId, profileId: claims.claims.sub.toLowerCase() }
})
