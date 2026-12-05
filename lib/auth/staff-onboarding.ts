import 'server-only'

import { createAdminClient } from '../supabase/admin'
import { createClient } from '../supabase/server'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export type StaffOnboardingEvent = 'accepted' | 'check_setup' | 'setup' | 'check_finish' | 'signout' | 'login'
export type StaffOnboardingContext = { profileId: string; branchId: string; generation: string | null; sessionId: string }

// Only cryptographically verified getClaims() output is accepted by callers.
// user_metadata is deliberately never used for onboarding authorization.
export function staffOnboardingContext(claims: Record<string, unknown>, branchId: string): StaffOnboardingContext {
  const profileId = claims.sub
  const sessionId = claims.session_id
  const metadata = claims.app_metadata
  const generation = metadata && typeof metadata === 'object' && 'swiftpress_staff_invitation_generation' in metadata
    ? metadata.swiftpress_staff_invitation_generation : null
  if (typeof profileId !== 'string' || !uuid.test(profileId) || !uuid.test(branchId) ||
      typeof sessionId !== 'string' || !uuid.test(sessionId) ||
      (generation !== null && (typeof generation !== 'string' || !uuid.test(generation)))) {
    throw new Error('Staff onboarding session is invalid.')
  }
  return { profileId, branchId, sessionId, generation: generation as string | null }
}

// Not a Server Action. Browser roles cannot call the database attestation RPC.
// Each fixed call site must first complete its actual Supabase Auth operation.
export async function recordStaffOnboarding(context: StaffOnboardingContext, event: StaffOnboardingEvent): Promise<boolean> {
  const admin = createAdminClient()
  const { data, error } = await admin.rpc('swiftpress_record_staff_onboarding', {
    p_profile_id: context.profileId, p_branch_id: context.branchId,
    p_generation: context.generation, p_session_id: context.sessionId, p_event: event,
  })
  // Application-first compatibility: absence may allow an already-active legacy
  // assignment to sign in, but never activates a branch or records onboarding.
  if (event === 'login' && error && ['PGRST202', '42883'].includes(error.code)) {
    const [branch, profile] = await Promise.all([
      admin.from('branches').select('is_active').eq('id', context.branchId).maybeSingle(),
      admin.from('profiles').select('id,role,branch_id,is_active').eq('id', context.profileId).maybeSingle(),
    ])
    if (!branch.error && !profile.error && branch.data?.is_active === true &&
        profile.data?.id === context.profileId && profile.data.role === 'branch_admin' &&
        profile.data.is_active === true && profile.data.branch_id === context.branchId) return false
    throw new Error('Staff onboarding is unavailable for this branch.')
  }
  if (error) throw new Error('Staff onboarding could not be checked. Please retry.', { cause: error })
  if (typeof data !== 'boolean') throw new Error('Staff onboarding could not be verified. Contact your Super Admin.')
  return data
}

// Callers supply only verified getClaims() output. This path grants no operational role.
export async function resolveStaffOnboardingContext(claims: Record<string, unknown>): Promise<StaffOnboardingContext> {
  if (typeof claims.sub !== 'string' || !uuid.test(claims.sub)) throw new Error('Invalid onboarding identity.')
  const admin = createAdminClient()
  const { data, error } = await admin.rpc('get_staff_onboarding_assignment', { p_profile_id: claims.sub })
  if (error && ['PGRST202', '42883'].includes(error.code)) {
    const supabase = await createClient()
    const [role, branch] = await Promise.all([supabase.rpc('current_user_role'), supabase.rpc('current_branch_id')])
    if (!role.error && role.data === 'branch_admin' && !branch.error && typeof branch.data === 'string' && uuid.test(branch.data)) {
      return staffOnboardingContext(claims, branch.data)
    }
  }
  if (error) throw new Error('Current onboarding assignment could not be checked.', { cause: error })
  if (typeof data !== 'string' || !uuid.test(data)) throw new Error('Current onboarding assignment is unavailable.')
  return staffOnboardingContext(claims, data)
}
