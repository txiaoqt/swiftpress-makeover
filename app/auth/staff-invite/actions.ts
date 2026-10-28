'use server'

import { cookies } from 'next/headers'
import { redirect } from 'next/navigation'
import { createClient } from '../../../lib/supabase/server'
import { recordStaffOnboarding, staffOnboardingContext } from '../../../lib/auth/staff-onboarding'

export async function continueStaffInviteAction(form: FormData) {
  const supabase = await createClient()
  const token = form.get('tokenHash')
  const tokenHash = typeof token === 'string' ? token.trim() : ''
  if (!tokenHash || tokenHash.length > 2048) {
    await supabase.auth.signOut({ scope: 'local' })
    redirect('/auth/staff-invite/error')
  }

  let verification: Awaited<ReturnType<typeof supabase.auth.verifyOtp>>
  try {
    verification = await supabase.auth.verifyOtp({ token_hash: tokenHash, type: 'invite' })
  } catch {
    await supabase.auth.signOut({ scope: 'local' })
    redirect('/auth/staff-invite/error')
  }
  const { data, error } = verification
  if (error || !data.user?.id || !data.session) {
    await supabase.auth.signOut({ scope: 'local' })
    redirect('/auth/staff-invite/error')
  }
  const { data: claims, error: claimsError } = await supabase.auth.getClaims(data.session.access_token)
  const [{ data: role, error: roleError }, { data: branchId, error: branchError }] = await Promise.all([
    supabase.rpc('current_user_role'), supabase.rpc('current_branch_id'),
  ])
  const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
  if (claimsError || claims?.claims?.sub !== data.user.id || roleError || branchError ||
      role !== 'branch_admin' || typeof branchId !== 'string' || !uuidPattern.test(branchId)) {
    await supabase.auth.signOut({ scope: 'local' })
    redirect('/auth/staff-invite/error')
  }
  try {
    await recordStaffOnboarding(staffOnboardingContext(claims.claims, branchId), 'accepted')
  } catch {
    await supabase.auth.signOut({ scope: 'local' })
    redirect('/auth/staff-invite/error')
  }
  const store = await cookies()
  store.set('swiftpress_staff_invite_setup', data.user.id, {
    httpOnly: true, sameSite: 'lax', secure: process.env.NODE_ENV === 'production', path: '/', maxAge: 600,
  })
  redirect('/auth/staff-invite/setup')
}
