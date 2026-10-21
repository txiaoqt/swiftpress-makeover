'use server'

import { requireSuperAdmin } from '../../../lib/auth/super-admin'

export async function verifySuperBroadcastScope(accountId: string): Promise<boolean> {
  const { supabase } = await requireSuperAdmin()
  const { data, error } = await supabase.auth.getClaims()
  return !error && data?.claims?.sub === accountId
}
