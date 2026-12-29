'use server'

import { cookies } from '@/web/customer-context.mjs'
import { redirect } from '@/web/nav'
import { createClient } from '../../../lib/supabase/server'
import { recordStaffOnboarding, resolveStaffOnboardingContext } from '../../../lib/auth/staff-onboarding'
import { createAdminClient } from '../../../lib/supabase/admin'

export async function continueStaffInviteAction(form: FormData) {
  return acceptStaffToken(form, 'invite')
}

export async function continueStaffRecoveryAction(form: FormData) {
  return acceptStaffToken(form, 'recovery')
}

async function acceptStaffToken(form: FormData, kind: 'invite' | 'recovery') {
  const supabase = await createClient()
  const token = form.get('tokenHash')
  const tokenHash = typeof token === 'string' ? token.trim() : ''
  if (!tokenHash || tokenHash.length > 2048) {
    await supabase.auth.signOut({ scope: 'local' })
    redirect('/auth/staff-invite/error')
  }

  let verification: Awaited<ReturnType<typeof supabase.auth.verifyOtp>>
  try {
    verification = await supabase.auth.verifyOtp({ token_hash: tokenHash, type: kind })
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
    if (kind === 'recovery') {
      const valid = await createAdminClient().rpc('verify_staff_recovery_generation', { p_profile: context.profileId, p_generation: context.generation })
      if (valid.error || valid.data !== true) throw new Error('Recovery is not the protected current generation')
    }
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
