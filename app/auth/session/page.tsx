import { redirect } from 'next/navigation'
import { createClient } from '../../../lib/supabase/server'

// A shared-cookie account switch may change roles. Resolve the destination from
// current server authority instead of reopening the previous account's URL.
export default async function SessionChangedPage() {
  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError && (claimsError.status === 0 || (claimsError.status ?? 0) >= 500 || claimsError.name === 'AuthRetryableFetchError')) throw new Error('Session verification is temporarily unavailable. Please retry.')
  if (claimsError || !claims?.claims?.sub) redirect('/login')
  const { data: role, error } = await supabase.rpc('current_user_role')
  if (error) throw new Error('Current account access could not be verified. Please retry.')
  const portal = process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL
  if (portal && role !== portal) redirect('/auth/error')
  // Destination pages retain all role, branch, recovery and onboarding checks.
  if (role === 'customer') redirect('/branch-selection')
  if (role === 'branch_admin') redirect('/staff')
  if (role === 'super_admin') redirect('/super-admin')
  redirect('/auth/error')
}
