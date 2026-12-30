import { cache } from 'react'
import { cookies } from '@/web/customer-context.mjs'
import { redirect } from '@/web/nav'
import { createClient } from '../supabase/server'
import { readWithRecovery } from '../backend/read-recovery'
import { isTemporaryDependencyFailure } from '../backend/rpc-failure'

const passwordRecoveryCookieName =
  'swiftpress_password_recovery'

async function verifiedIdentity() {
  const supabase = await createClient()

  const {
    data: claimsData,
    error: claimsError,
  } = await supabase.auth.getClaims()

  const subject = claimsData?.claims?.sub

  if (isTemporaryDependencyFailure(claimsError) || claimsError?.status === 429) return null

  if (
    claimsError ||
    typeof subject !== 'string' ||
    subject.trim().length === 0
  ) {
    redirect('/login')
  }

  return { supabase, customerId: subject }
}

async function checkRecovery() {
  const cookieStore = await cookies()
  const recoveryMarker =
    cookieStore.get(passwordRecoveryCookieName)?.value

  if (recoveryMarker) {
    redirect('/reset-password')
  }

}

function assertCustomer({ data: profileRole, error: profileRoleError }: { data: unknown; error: unknown }) {
  if (profileRoleError) throw new Error('Customer access could not be checked. Please retry when the service is available.')
  if (profileRole !== 'customer') {
    redirect('/auth/error')
  }
}

// Cache only within one React server request; never share positive authority across requests.
export const requireRegisteredCustomer = cache(async () => {
  const session = await verifiedIdentity()
  if (!session) throw new Error('Session verification is temporarily unavailable. Please retry.')
  // Both reads must succeed before returning the authorized session.
  const [, role] = await Promise.all([checkRecovery(), session.supabase.rpc('current_user_role')])
  assertCustomer(role)
  return session
})

// Only the public branch lookup is independent of the role result. Never expose
// the session to the action until the current customer role has been confirmed.
export async function requireCustomerForBranchSelection(branchId: string) {
  // A dependency outage must leave the form retryable, without authorizing
  // a write, clearing the session, or swallowing a navigation redirect.
  try {
    const session = await verifiedIdentity()
    if (!session) return null
    await checkRecovery()
    return await verifyBranch(session.supabase, branchId)
  } catch (error) {
    if (isTemporaryDependencyFailure(error)) return null
    throw error
  }
}

async function verifyBranch(supabase: Awaited<ReturnType<typeof createClient>>, branchId: string) {
  // Each retry gets a fresh signal. Stay below the edge transport's 3s retry
  // threshold so a stalled read cannot trigger nested retries.
  const deadline = () => AbortSignal.timeout(2500)
  const [role, branch] = await Promise.all([
    readWithRecovery('current_user_role', () =>
      supabase.rpc('current_user_role').abortSignal(deadline()).retry(false)),
    readWithRecovery('public_active_branches', () =>
      supabase.from('public_active_branches').select('id').eq('id', branchId)
        .abortSignal(deadline()).maybeSingle().retry(false)),
  ])
  if (role.error) return null
  assertCustomer(role)
  return { supabase, branch }
}
