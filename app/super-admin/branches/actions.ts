'use server'

import { revalidatePath } from '@/web/invalidation'
import { randomUUID } from 'node:crypto'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { createAdminClient } from '../../../lib/supabase/admin'
import { getStaffSiteUrl } from '../../../lib/supabase/config'
import { getBranchManagement } from '../../../lib/super-admin/branch-management'

export type BranchActionState = { status: 'idle' | 'error' | 'success' | 'reconcile'; message: string }
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const read = (form: FormData, key: string) => String(form.get(key) ?? '').trim()

async function deleteCreatedIdentity(admin: ReturnType<typeof createAdminClient>, createdId: string): Promise<boolean> {
  try {
    const { error } = await admin.auth.admin.deleteUser(createdId)
    return !error
  } catch {
    return false
  }
}

export async function createBranchAction(_state: BranchActionState, form: FormData): Promise<BranchActionState> {
  const { supabase } = await requireSuperAdmin()
  const name = read(form, 'name')
  const address = read(form, 'address')
  const fullName = read(form, 'fullName')
  const email = read(form, 'email').toLowerCase()
  if (!name || !address || !fullName || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
      name.length > 200 || address.length > 1000 || fullName.length > 200 || email.length > 320) {
    return { status: 'error', message: 'Enter a branch name, address, and valid initial administrator name and email.' }
  }
  const current = await getBranchManagement()
  if (current.branches.some((branch) => branch.name.toLocaleLowerCase() === name.toLocaleLowerCase())) {
    return { status: 'error', message: 'A branch with this name already exists.' }
  }

  const capability = await supabase.rpc('get_super_admin_staff_onboarding_capability')
  if (capability.error || capability.data !== 1) return { status: 'error', message: 'Staff onboarding is temporarily unavailable. No account or invitation was created.' }
  const invitationGeneration = randomUUID()
  const admin = createAdminClient()
  let reserved: Awaited<ReturnType<typeof admin.auth.admin.createUser>>
  try {
    reserved = await admin.auth.admin.createUser({ email, app_metadata: { swiftpress_staff_invitation_generation: invitationGeneration } })
  } catch {
    return { status: 'error', message: 'Unable to create the initial Branch Admin Auth account. No invitation was sent.' }
  }
  const { data: created, error: reserveError } = reserved
  if (reserveError) {
    if (reserveError.code === 'email_exists' || reserveError.code === 'user_already_exists' ||
        /already (?:been )?(?:registered|exists)|duplicate/i.test(reserveError.message)) {
      return { status: 'error', message: 'SA-1 cannot reuse an existing Auth account. Use a new email for the initial Branch Admin.' }
    }
    return { status: 'error', message: 'Unable to create the initial Branch Admin Auth account. No invitation was sent.' }
  }
  const createdId = created.user?.id
  if (!createdId || !uuidPattern.test(createdId) || created.user.email?.trim().toLowerCase() !== email) {
    return { status: 'reconcile', message: 'The created Auth identity could not be confirmed. Contact the technical lead before retrying.' }
  }

  let invitedId: string | undefined
  let invitedEmail: string | undefined
  try {
    const { data: invited, error: inviteError } = await admin.auth.admin.inviteUserByEmail(email, {
      redirectTo: `${getStaffSiteUrl()}/auth/staff-invite`,
    })
    if (!inviteError) {
      invitedId = invited.user?.id
      invitedEmail = invited.user?.email
    }
  } catch {
    // The reserved identity is still the only Auth user eligible for cleanup.
  }
  if (!invitedId) {
    if (!await deleteCreatedIdentity(admin, createdId)) {
      return { status: 'reconcile', message: 'Invitation failed and the created Auth account could not be removed. Contact the technical lead before retrying.' }
    }
    return { status: 'error', message: 'Invitation failed. The Auth account created for this request was removed.' }
  }
  if (invitedId !== createdId || invitedEmail?.trim().toLowerCase() !== email) {
    const removed = await deleteCreatedIdentity(admin, createdId)
    return { status: 'reconcile', message: removed
      ? 'Invitation identity did not match the created account. The created account was removed; contact the technical lead before retrying.'
      : 'Invitation identity did not match the created account and cleanup failed. Contact the technical lead before retrying.' }
  }
  let branchId: unknown
  let createError = true
  try {
    const result = await supabase.rpc('create_branch_with_invited_admin', {
      p_branch_name: name,
      p_branch_address: address,
      p_branch_admin_profile_id: createdId,
      p_branch_admin_full_name: fullName,
      p_invitation_generation: invitationGeneration,
    })
    branchId = result.data
    createError = Boolean(result.error)
  } catch {
    // Reconcile a thrown RPC response through the protected branch projection.
  }
  if (!createError && typeof branchId === 'string' && uuidPattern.test(branchId)) {
    revalidatePath('/super-admin')
    revalidatePath('/super-admin/branches')
    return { status: 'success', message: 'Branch created inactive. The initial Branch Admin invitation was sent.' }
  }

  let reconciled: Awaited<ReturnType<typeof getBranchManagement>>
  try {
    reconciled = await getBranchManagement()
  } catch {
    return { status: 'reconcile', message: 'Invitation sent, but branch creation could not be confirmed. Contact the technical lead for reconciliation before retrying.' }
  }
  if (reconciled.branches.some((branch) => branch.branch_admin?.profile_id === createdId)) {
    revalidatePath('/super-admin/branches')
    return { status: 'reconcile', message: 'Invitation sent and the Branch Admin profile exists. Confirm branch details before proceeding.' }
  }
  if (reconciled.branches.some((branch) => branch.name.toLocaleLowerCase() === name.toLocaleLowerCase())) {
    return { status: 'reconcile', message: 'Invitation sent, but branch creation remains ambiguous. Contact the technical lead before retrying.' }
  }
  if (!await deleteCreatedIdentity(admin, createdId)) {
    return { status: 'reconcile', message: 'Branch creation failed and the created Auth account could not be removed. Contact the technical lead before retrying.' }
  }
  return { status: 'error', message: 'Branch creation failed. The Auth account created for this request was removed.' }
}

async function changeBranchStatus(form: FormData, operation: 'activate_branch' | 'deactivate_branch'): Promise<BranchActionState> {
  const { supabase } = await requireSuperAdmin()
  const branchId = read(form, 'branchId')
  if (!uuidPattern.test(branchId)) return { status: 'error', message: 'Invalid branch identifier.' }
  if (operation === 'activate_branch') {
    const capability = await supabase.rpc('get_super_admin_staff_onboarding_capability')
    if (capability.error || capability.data !== 1) return { status: 'error', message: 'Branch activation is temporarily unavailable until the onboarding contract is ready.' }
  }
  const { error } = await supabase.rpc(operation, { p_branch_id: branchId })
  if (error) return { status: 'error', message: operation === 'activate_branch' ? 'Unable to activate branch. Initial admin setup and a subsequent login are required; legacy branches need Technical Lead reconciliation. Exactly one active Branch Admin must be assigned.' : 'Unable to deactivate branch.' }
  revalidatePath('/super-admin')
  revalidatePath('/super-admin/branches')
  return { status: 'success', message: operation === 'activate_branch' ? 'Branch activated.' : 'Branch deactivated.' }
}

export async function activateBranchAction(_state: BranchActionState, form: FormData) {
  return changeBranchStatus(form, 'activate_branch')
}

export async function deactivateBranchAction(_state: BranchActionState, form: FormData) {
  if (read(form, 'confirmation') !== 'deactivate') return { status: 'error' as const, message: 'Confirm deactivation before continuing.' }
  return changeBranchStatus(form, 'deactivate_branch')
}
