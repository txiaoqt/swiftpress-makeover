import { redirect } from 'next/navigation'

import { createClient } from '../supabase/server'

export async function requireSuperAdmin() {
  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || !claims?.claims?.sub) redirect('/login')

  const { data: role, error } = await supabase.rpc('current_user_role')
  if (error || role !== 'super_admin') redirect('/auth/error')
  return { supabase }
}
