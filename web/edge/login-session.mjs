import { createClient } from '../../lib/supabase/server'
import { clearCustomerTransientSessionState } from '../../lib/auth/customer-session-state'
import {
  recordStaffOnboarding,
  resolveStaffOnboardingContext,
  staffOnboardingContext,
} from '../../lib/auth/staff-onboarding'
import { isTemporaryDependencyFailure } from '../../lib/backend/rpc-failure'
import { cookies } from './runtime.mjs'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const methods = new Set(['password', 'totp', 'mfa/totp', 'mfa/phone', 'mfa/webauthn'])
const failed = (temporary = false) => Response.json({ ok: false, temporary })

function passwordSession(claims) {
  if (!Array.isArray(claims?.amr)) return false
  const used = claims.amr.map((entry) => typeof entry === 'string' ? entry : entry?.method)
  return used.includes('password') && used.every((method) => methods.has(method))
}

async function authority(supabase, operation) {
  const { data, error, status } = await supabase.rpc(operation)
  if (error) throw Object.assign(new Error('Authorization check failed', { cause: error }), { status })
  return data
}

export async function completeLogin(req, expectedRole) {
  const input = await req.json().catch(() => null)
  if (typeof input?.subject !== 'string' || !uuid.test(input.subject)) return failed()
  if (input.role !== expectedRole && !(expectedRole === 'branch_admin' && input.role === null)) return failed()
  try {
    // This completion signal never grants access. Without a staff attestation
    // or cookie change there is no server-side work to authorize.
    const cleanupOnly = input.role === 'customer' || input.role === 'super_admin'
    if (cleanupOnly) {
      if (input.branchId != null) return failed()
      const jar = await cookies()
      if (!jar.get('swiftpress_selected_branch') && !jar.get('swiftpress_password_recovery')) {
        return Response.json({ ok: true })
      }
    }
    const supabase = await createClient()
    const { data, error } = await supabase.auth.getClaims()
    if (error) throw error
    const claims = data?.claims
    if (!passwordSession(claims) || claims.sub !== input.subject) return failed()

    if (cleanupOnly) {
      await clearCustomerTransientSessionState()
      return Response.json({ ok: true })
    }

    // The browser's role and branch only detect a session switch or stale selection.
    const role = await authority(supabase, 'current_user_role')
    if (role !== input.role) return failed()
    if (role === 'branch_admin' || role === null) {
      let context
      if (role === null) {
        // An inactive invitation may have an assignment without an operational role.
        context = await resolveStaffOnboardingContext(claims)
        if (input.branchId != null && input.branchId !== context.branchId) return failed()
      } else {
        const branch = await authority(supabase, 'current_branch_id')
        if (typeof branch !== 'string' || !uuid.test(branch) || branch !== input.branchId) return failed()
        context = staffOnboardingContext(claims, branch)
      }
      await recordStaffOnboarding(context, 'login')
      const [actualRole, actualBranch] = await Promise.all([
        authority(supabase, 'current_user_role'),
        authority(supabase, 'current_branch_id'),
      ])
      if (actualRole !== 'branch_admin' || actualBranch !== context.branchId) return failed()
    } else {
      return failed()
    }

    await clearCustomerTransientSessionState()
    return Response.json({ ok: true })
  } catch (error) {
    return failed(isTemporaryDependencyFailure(error))
  }
}
