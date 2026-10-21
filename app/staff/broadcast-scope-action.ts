'use server'

import { requireBranchAdmin } from '../../lib/auth/branch-admin'

export async function verifyStaffBroadcastScope(accountId: string, branchId: string): Promise<boolean> {
  const { supabase, branchId: currentBranch } = await requireBranchAdmin()
  const { data, error } = await supabase.auth.getClaims()
  return !error && data?.claims?.sub === accountId && currentBranch === branchId
}
