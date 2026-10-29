'use server'

import { cookies } from 'next/headers'
import { redirect } from 'next/navigation'
import { createClient } from '../../../lib/supabase/server'
import { recordStaffOnboarding, resolveStaffOnboardingContext } from '../../../lib/auth/staff-onboarding'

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
  if (claimsError || claims?.claims?.sub !== data.user.id) {
    await supabase.auth.signOut({ scope: 'local' })
    redirect('/auth/staff-invite/error')
  }
  try {
    const context = await resolveStaffOnboardingContext(claims.claims)
    await recordStaffOnboarding(context, 'accepted')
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
