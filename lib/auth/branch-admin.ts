import { redirect } from 'next/navigation'

import { createClient } from '../supabase/server'

// Transient database failures are not authorization decisions. Never grant access
// unless both protected identity checks succeed.
export async function requireBranchAdmin() {
  const supabase = await createClient()
  const { data: claims } = await supabase.auth.getClaims()
  if (!claims?.claims?.sub) redirect('/login')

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

  return { supabase, branchId }
}
