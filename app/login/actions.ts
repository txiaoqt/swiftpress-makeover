'use server'

import { isTemporaryDependencyFailure } from '../../lib/backend/rpc-failure'
import { revalidatePath } from '@/web/invalidation'
import { redirect } from '@/web/nav'

import { recordStaffOnboarding, staffOnboardingContext, resolveStaffOnboardingContext } from '../../lib/auth/staff-onboarding'
import { clearCustomerTransientSessionState } from '../../lib/auth/customer-session-state'
import { createClient } from '../../lib/supabase/server'

export type LoginActionState = {
  status: 'idle' | 'error'
  message: string
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function readText(formData: FormData, name: string) {
  const value = formData.get(name)

  return typeof value === 'string' ? value : ''
}

function isValidEmail(value: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)
}

async function rejectAuthenticatedSession(
  supabase: Awaited<ReturnType<typeof createClient>>,
  message: string,
): Promise<LoginActionState> {
  await supabase.auth.signOut({
    scope: 'local',
  })

  return {
    status: 'error',
    message,
  }
}

export async function loginAction(
  _previousState: LoginActionState,
  formData: FormData,
): Promise<LoginActionState> {
  const email = readText(formData, 'email')
    .trim()
    .toLowerCase()

  const password = readText(
    formData,
    'password',
  )

  if (!isValidEmail(email) || !password) {
    return {
      status: 'error',
      message: 'Enter your email address and password.',
    }
  }

  const supabase = await createClient()

  const { data: signInData, error: signInError } =
    await supabase.auth.signInWithPassword({
      email,
      password,
    })

  if (signInError) {
    return {
      status: 'error',
      message:
        'Unable to sign in. Check your email and password and make sure your email has been verified.',
    }
  }

  /*
   * Remove customer-only transient cookies left by a previous browser
   * session. This does not grant or remove any authorization role.
   */
  await clearCustomerTransientSessionState()

  let {
    data: profileRole,
    error: profileRoleError,
  } = await supabase.rpc(
    'current_user_role',
  )

  if (profileRoleError) return { status: 'error', message: 'Your sign-in succeeded, but SwiftPress could not check your profile. Please try again.' }

  if (!profileRoleError && profileRole === null) {
    try {
      if (!signInData?.user?.id || !signInData.session) throw new Error('Missing password-login session')
      const { data: verified, error } = await supabase.auth.getClaims(signInData.session.access_token)
      if (error) throw error
      if (verified?.claims?.sub !== signInData.user.id) throw new Error('Invalid password-login identity')
      const context = await resolveStaffOnboardingContext(verified.claims)
      await recordStaffOnboarding(context, 'login')
      const authority = await supabase.rpc('current_user_role')
      profileRole = authority.data
      profileRoleError = authority.error
    } catch (error) {
      if (isTemporaryDependencyFailure(error)) return { status: 'error', message: 'Sign-in verification is temporarily unavailable. Please try again.' }
      return rejectAuthenticatedSession(supabase, 'Unable to complete Branch Admin onboarding. Contact your Super Admin.')
    }
  }
  if (profileRoleError || !profileRole) {
    return rejectAuthenticatedSession(
      supabase,
      'Unable to sign in. This account does not have an active SwiftPress profile.',
    )
  }

  revalidatePath('/', 'layout')

  if (profileRole === 'customer') {
    redirect('/branch-selection')
  }

  if (profileRole === 'branch_admin') {
    const {
      data: branchId,
      error: branchError,
    } = await supabase.rpc(
      'current_branch_id',
    )

    if (branchError) return { status: 'error', message: 'Your sign-in succeeded, but your branch could not be checked. Please try again.' }

    if (
      typeof branchId !== 'string' ||
      !uuidPattern.test(branchId)
    ) {
      return rejectAuthenticatedSession(
        supabase,
        'Unable to sign in. This Branch Admin account does not have a valid branch assignment.',
      )
    }

    try {
      if (!signInData?.user?.id || !signInData.session) throw new Error('Missing password-login session')
      const { data: claims, error: claimsError } = await supabase.auth.getClaims(signInData.session.access_token)
      if (claimsError) throw claimsError
      if (!claims?.claims) throw new Error('Invalid password-login session')
      const context = staffOnboardingContext(claims.claims, branchId)
      if (context.profileId !== signInData.user.id) throw new Error('Password-login identity changed')
      await recordStaffOnboarding(context, 'login')
      const [role, branch] = await Promise.all([supabase.rpc('current_user_role'), supabase.rpc('current_branch_id')])
      if (role.error || branch.error) return { status: 'error', message: 'Branch verification is temporarily unavailable. Please try again.' }
      if (role.data !== 'branch_admin' || branch.data !== branchId) throw new Error('Operational authority changed')
    } catch (error) {
      if (isTemporaryDependencyFailure(error)) return { status: 'error', message: 'Sign-in verification is temporarily unavailable. Please try again.' }
      return rejectAuthenticatedSession(supabase, 'Unable to complete Branch Admin onboarding. Contact your Super Admin.')
    }
    redirect('/staff')
  }

  if (profileRole === 'super_admin') {
    redirect('/super-admin')
  }

  return rejectAuthenticatedSession(
    supabase,
    'Unable to sign in. This account is not authorized for SwiftPress.',
  )
}
