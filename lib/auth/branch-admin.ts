import { redirect } from 'next/navigation'

import { createClient } from '../supabase/server'

export async function requireBranchAdmin() {
  const supabase = await createClient()
  const { data: claims } = await supabase.auth.getClaims()
  if (!claims?.claims?.sub) redirect('/login')

  const [{ data: role, error: roleError }, { data: branchId, error: branchError }] = await Promise.all([
    supabase.rpc('current_user_role'),
    supabase.rpc('current_branch_id'),
  ])

  if (roleError || branchError || role !== 'branch_admin' || typeof branchId !== 'string') {
    redirect('/auth/error')
  }

  return { supabase, branchId }
}
