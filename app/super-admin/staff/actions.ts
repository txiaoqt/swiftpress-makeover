'use server'

import { revalidatePath } from '@/web/invalidation'
import { randomUUID } from 'node:crypto'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { createAdminClient } from '../../../lib/supabase/admin'
import { getStaffSiteUrl } from '../../../lib/supabase/config'
import { getStaffManagement } from '../../../lib/super-admin/staff-management'

export type StaffActionState = { status: 'idle' | 'success' | 'error' | 'reconcile'; message: string; recoveryLink?: string }
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const read = (form: FormData, key: string) => String(form.get(key) ?? '').trim()
const failure = (message: string): StaffActionState => ({ status: 'error', message })
const reconcile = (message: string): StaffActionState => ({ status: 'reconcile', message })
const refresh = () => {
  revalidatePath('/super-admin')
  revalidatePath('/super-admin/branches')
  revalidatePath('/super-admin/staff')
}
const expected = (form: FormData): string | null | undefined => {
  const value = read(form, 'expectedCurrentAdminId')
  return value === '' ? null : uuid.test(value) ? value : undefined
}

// Explicit Super Admin reconciliation. No email is sent and no account is
// created, deleted, reassigned or reset here. The recipient sets their password
// only after presenting the provider-verified, one-use recovery token.
export async function reconcileStaffOnboardingAction(_state: StaffActionState, form: FormData): Promise<StaffActionState> {
  const { supabase } = await requireSuperAdmin()
  const profileId = read(form, 'profileId'), branchId = read(form, 'branchId'), mode = read(form, 'mode'), evidence = read(form, 'evidence')
  if (!uuid.test(profileId) || !uuid.test(branchId) || !['confirm_legacy', 'recover'].includes(mode) || !evidence || evidence.length > 2000 || read(form, 'confirmation') !== 'yes') return failure('Confirm this reconciliation and provide the evidence or recovery reason.')
  let expectedRecord: unknown
  try { expectedRecord = JSON.parse(read(form, 'expectedOnboarding')) } catch { return failure('Refresh the staff directory before reconciling.') }
  const current = await getStaffManagement()
  const staff = current.staff.find(row => row.profile_id === profileId && row.branch_id === branchId && row.is_active)
  if (!staff || staff.onboarding_classification === undefined || current.branches.find(row => row.id === branchId)?.current_branch_admin_profile_id !== profileId) return failure('Current protected onboarding assignment is unavailable.')
  if (mode === 'recover' && !staff.email) return failure('Staff identity could not be checked. Refresh and retry before issuing recovery.')
  const generation = mode === 'recover' ? randomUUID() : null
  let result
  try { result = await supabase.rpc('reconcile_staff_onboarding', { p_profile: profileId, p_branch: branchId, p_expected: expectedRecord, p_mode: mode, p_generation: generation, p_evidence: evidence }) }
  catch { return reconcile('The reconciliation outcome is uncertain. Do not issue another recovery; ask the technical lead to inspect the protected assignment.') }
  if (result.error || result.data !== true) return result.error && ['PT409', '42501', '22023', 'PGRST202', '42883'].includes(result.error.code)
    ? failure('Onboarding reconciliation was not confirmed. Refresh the directory before another action.')
    : reconcile('The reconciliation outcome is uncertain. Ask the technical lead to inspect the protected assignment before another recovery.')
  refresh()
  if (mode === 'confirm_legacy') return { status: 'success', message: 'Historical access explicitly confirmed. No invitation completion was fabricated.' }
  try {
    const admin = createAdminClient()
    const identity = await admin.auth.admin.getUserById(profileId)
    if (identity.error || identity.data.user?.id !== profileId || identity.data.user.email?.trim().toLowerCase() !== staff.email) throw new Error('Identity changed')
    const update = await admin.auth.admin.updateUserById(profileId, { app_metadata: { ...identity.data.user.app_metadata, swiftpress_staff_invitation_generation: generation } })
    if (update.error || update.data.user?.id !== profileId || update.data.user.app_metadata?.swiftpress_staff_invitation_generation !== generation) throw new Error('Generation unconfirmed')
    const link = await admin.auth.admin.generateLink({ type: 'recovery', email: staff.email })
    if (link.error || link.data.user?.id !== profileId || !link.data.properties?.hashed_token) throw new Error('Recovery unconfirmed')
    const url = new URL('/auth/staff-recovery', getStaffSiteUrl())
    url.searchParams.set('token_hash', link.data.properties.hashed_token)
    return { status: 'success', message: 'Recovery is pending. Deliver this one-use link privately to this administrator. No email was sent. Acceptance, password setup, sign-out and a separate password sign-in are required.', recoveryLink: url.toString() }
  } catch {
    return reconcile('The protected recovery generation is pending, but its link could not be confirmed. Access remains pending. Ask the technical lead to reconcile before issuing another recovery.')
  }
}
async function deleteCreated(admin: ReturnType<typeof createAdminClient>, id: string) {
  try {
    const { error } = await admin.auth.admin.deleteUser(id)
    return !error
  } catch { return false }
}

export async function createStaffAction(_state: StaffActionState, form: FormData): Promise<StaffActionState> {
  const { supabase } = await requireSuperAdmin()
  const branchId = read(form, 'branchId')
  const fullName = read(form, 'fullName')
  const email = read(form, 'email').toLowerCase()
  const rendered = expected(form)
  if (!uuid.test(branchId) || rendered === undefined || !fullName || fullName.length > 200 ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 320) {
    return failure('Enter a valid branch, full name, and email.')
  }
  const current = await getStaffManagement()
  const branch = current.branches.find(b => b.id === branchId)
  if (!branch) return failure('Select an available branch.')
  if (branch.current_branch_admin_profile_id !== rendered) return failure('The current administrator changed. Refresh and retry.')
  if (rendered && read(form, 'confirmation') !== 'replace') return failure('Confirm replacement of the current administrator.')

  const capability = await supabase.rpc('get_super_admin_staff_onboarding_capability')
  if (capability.error || capability.data !== 1) return { status: 'error', message: 'Staff onboarding is temporarily unavailable. No account or invitation was created.' }
  const invitationGeneration = randomUUID()
  const admin = createAdminClient()
  let createdId: string | undefined
  try {
    const { data, error } = await admin.auth.admin.createUser({ email, app_metadata: { swiftpress_staff_invitation_generation: invitationGeneration } })
    if (error) return failure('Unable to create the Branch Admin account. If this email already has an account, use a different email.')
    createdId = data.user?.id
    if (!createdId || !uuid.test(createdId) || data.user.email?.trim().toLowerCase() !== email) {
      return reconcile('Created account identity could not be confirmed. Ask the technical lead to reconcile before retrying.')
    }
  } catch { return failure('Unable to create the Branch Admin account. No invitation was sent.') }

  let invitedId: string | undefined
  let invitedEmail: string | undefined
  try {
    const { data, error } = await admin.auth.admin.inviteUserByEmail(email, {
      redirectTo: `${getStaffSiteUrl()}/auth/staff-invite`,
    })
    if (!error) { invitedId = data.user?.id; invitedEmail = data.user?.email?.trim().toLowerCase() }
  } catch { /* Only the created identity is eligible for cleanup. */ }
  if (invitedId !== createdId || invitedEmail !== email) {
    const removed = await deleteCreated(admin, createdId)
    if (invitedId) return reconcile(removed
      ? 'Invitation identity did not match. The created account was removed; ask the technical lead to reconcile before retrying.'
      : 'Invitation identity did not match and cleanup failed. Ask the technical lead to reconcile before retrying.')
    return removed ? failure('Invitation failed. The created account was removed.') :
      reconcile('Invitation failed and account cleanup could not be confirmed. Ask the technical lead to reconcile before retrying.')
  }

  let resultId: unknown
  let rpcFailed = true
  try {
    const result = await supabase.rpc('replace_branch_admin_with_invitation', {
      p_branch_id: branchId,
      p_expected_current_admin_profile_id: rendered,
      p_replacement_profile_id: createdId,
      p_replacement_full_name: fullName,
      p_invitation_generation: invitationGeneration,
    })
    resultId = result.data
    rpcFailed = Boolean(result.error)
  } catch { /* Resolve the outcome through a new trusted projection. */ }
  if (!rpcFailed && resultId === createdId) {
    refresh()
    return { status: 'success', message: rendered
      ? 'Replacement saved and invitation sent. The previous administrator is now inactive.'
      : 'Administrator assigned and invitation sent. Branch status did not change.' }
  }
  let checked: Awaited<ReturnType<typeof getStaffManagement>>
  try { checked = await getStaffManagement() }
  catch { return reconcile('Invitation sent, but the staff change could not be confirmed. Ask the technical lead to reconcile before retrying.') }
  if (checked.staff.some(s => s.profile_id === createdId) ||
      checked.branches.find(b => b.id === branchId)?.current_branch_admin_profile_id !== rendered) {
    refresh()
    return reconcile('Invitation sent and staff state changed. Review the directory and ask the technical lead to reconcile before retrying.')
  }
  if (!await deleteCreated(admin, createdId)) return reconcile('Staff assignment failed and created account cleanup could not be confirmed. Ask the technical lead to reconcile before retrying.')
  return failure('Staff assignment failed. The account created for this request was removed.')
}

export async function activateExistingStaffAction(_state: StaffActionState, form: FormData): Promise<StaffActionState> {
  const { supabase } = await requireSuperAdmin()
  const profileId = read(form, 'profileId')
  const branchId = read(form, 'branchId')
  const rendered = expected(form)
  if (!uuid.test(profileId) || !uuid.test(branchId) || rendered === undefined) return failure('Invalid staff or branch selection.')
  const current = await getStaffManagement()
  const profile = current.staff.find(s => s.profile_id === profileId)
  const branch = current.branches.find(b => b.id === branchId)
  if (!profile || profile.is_active || !branch) return failure('Select an inactive Branch Admin and available branch.')
  if (branch.current_branch_admin_profile_id !== rendered) return failure('The current administrator changed. Refresh and retry.')
  if (rendered && read(form, 'confirmation') !== 'replace') return failure('Confirm replacement of the current administrator.')
  const { data, error } = await supabase.rpc('replace_branch_admin', {
    p_branch_id: branchId,
    p_expected_current_admin_profile_id: rendered,
    p_replacement_profile_id: profileId,
    p_replacement_full_name: profile.full_name,
  })
  if (error || data !== profileId) return failure('Unable to activate or assign this administrator. Refresh and review current staff state.')
  refresh()
  return { status: 'success', message: rendered ? 'Administrator replaced. The previous administrator is now inactive.' : 'Administrator activated and assigned.' }
}

export async function deactivateStaffAction(_state: StaffActionState, form: FormData): Promise<StaffActionState> {
  const { supabase } = await requireSuperAdmin()
  const profileId = read(form, 'profileId')
  if (!uuid.test(profileId)) return failure('Invalid staff identifier.')
  if (read(form, 'confirmation') !== 'deactivate') return failure('Confirm staff deactivation.')
  const current = await getStaffManagement()
  const profile = current.staff.find(s => s.profile_id === profileId)
  if (!profile) return failure('Branch Admin profile not found. Refresh and retry.')
  if (profile.is_active && profile.branch_is_active) return failure('Replace the administrator or deactivate the branch first.')
  const { error } = await supabase.rpc('deactivate_branch_admin', { p_profile_id: profileId })
  if (error) return failure('Unable to deactivate this administrator. Replace the administrator or deactivate the branch first, then refresh.')
  refresh()
  return { status: 'success', message: 'Administrator deactivated. The Auth account and history remain.' }
}
