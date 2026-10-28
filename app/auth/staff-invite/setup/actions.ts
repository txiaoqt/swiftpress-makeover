'use server'

import { cookies } from 'next/headers'
import { redirect } from 'next/navigation'
import { createClient } from '../../../../lib/supabase/server'
import { recordStaffOnboarding, staffOnboardingContext } from '../../../../lib/auth/staff-onboarding'

export type StaffInviteState = { status: 'idle' | 'error' | 'success'; message: string }

export async function setStaffInvitePasswordAction(_state: StaffInviteState, form: FormData): Promise<StaffInviteState> {
  const store = await cookies()
  const marker = store.get('swiftpress_staff_invite_setup')?.value
  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  const [{ data: role, error: roleError }, { data: branchId, error: branchError }] = await Promise.all([
    supabase.rpc('current_user_role'), supabase.rpc('current_branch_id'),
  ])
  if (!marker || claimsError || claims?.claims?.sub !== marker || roleError || branchError ||
      role !== 'branch_admin' || typeof branchId !== 'string' ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(branchId)) {
    return { status: 'error', message: 'Invitation session expired or invalid. Request a new invitation.' }
  }
  const password = form.get('password')
  const confirm = form.get('confirmPassword')
  if (typeof password !== 'string' || password.length < 6) return { status: 'error', message: 'Password must contain at least 6 characters.' }
  if (password !== confirm) return { status: 'error', message: 'The passwords do not match.' }
  let context
  try {
    context = staffOnboardingContext(claims.claims, branchId)
    await recordStaffOnboarding(context, 'check_setup')
  } catch {
    return { status: 'error', message: 'Invitation session expired or changed. Contact your Super Admin.' }
  }
  const { error } = await supabase.auth.updateUser({ password })
  if (error) return { status: 'error', message: 'Unable to set your password. Try the invitation again.' }
  try { await recordStaffOnboarding(context, 'setup') }
  catch { return { status: 'error', message: 'Password was set, but onboarding could not be confirmed. Contact your Super Admin.' } }
  return { status: 'success', message: 'Password set. Finish to sign in through the normal login page.' }
}

export async function finishStaffInviteAction() {
  const store = await cookies()
  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  const [{ data: role, error: roleError }, { data: branchId, error: branchError }] = await Promise.all([
    supabase.rpc('current_user_role'), supabase.rpc('current_branch_id'),
  ])
  if (claimsError || !claims?.claims?.sub || store.get('swiftpress_staff_invite_setup')?.value !== claims.claims.sub ||
      roleError || branchError || role !== 'branch_admin' || typeof branchId !== 'string') {
    throw new Error('Invitation session is invalid.')
  }
  const context = staffOnboardingContext(claims.claims, branchId)
  await recordStaffOnboarding(context, 'check_finish')
  const { error } = await supabase.auth.signOut({ scope: 'local' })
  if (error) throw new Error('Unable to end the invitation session.')
  // Record only after Auth confirms sign-out, using the already verified context.
  await recordStaffOnboarding(context, 'signout')
  store.delete('swiftpress_staff_invite_setup')
  redirect('/login')
}
