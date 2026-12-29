import { isTemporaryDependencyFailure } from '../../../lib/backend/rpc-failure'
import { PortalResponse } from '@/web/edge/runtime.mjs'
import { clearCustomerTransientSessionState } from '../../../lib/auth/customer-session-state'
import { getSiteUrl } from '../../../lib/supabase/config'
import { createClient } from '../../../lib/supabase/server'
import { createAdminClient } from '../../../lib/supabase/admin'

function applicationRedirect(path: string) {
  return PortalResponse.redirect(
    new URL(path, getSiteUrl()),
  )
}

async function rejectEstablishedSession(
  supabase: Awaited<ReturnType<typeof createClient>>,
  staffGoogle = false,
) {
  await supabase.auth.signOut({
    scope: 'local',
  })

  return applicationRedirect(staffGoogle ? '/auth/error?reason=staff-google' : '/auth/error')
}

export async function GET(request: Request) {
  const requestUrl = new URL(request.url)

  const code =
    requestUrl.searchParams.get('code')?.trim()

  const providerError =
    requestUrl.searchParams.get('error')

  if (providerError || !code) {
    return applicationRedirect('/auth/error')
  }

  const supabase = await createClient()

  const {
    data: exchangeData,
    error: exchangeError,
  } = await supabase.auth.exchangeCodeForSession(
    code,
  )

  if (exchangeError && isTemporaryDependencyFailure(exchangeError)) return applicationRedirect('/auth/error?reason=unavailable')

  if (
    exchangeError ||
    !exchangeData.session ||
    !exchangeData.user
  ) {
    return rejectEstablishedSession(supabase)
  }

  await clearCustomerTransientSessionState()

  const {
    data: claimsData,
    error: claimsError,
  } = await supabase.auth.getClaims()

  if (claimsError && isTemporaryDependencyFailure(claimsError)) return applicationRedirect('/auth/error?reason=unavailable')

  if (
    claimsError ||
    !claimsData?.claims?.sub
  ) {
    return rejectEstablishedSession(supabase)
  }

  if (
    claimsData.claims.sub !==
    exchangeData.user.id
  ) {
    return rejectEstablishedSession(supabase)
  }

  const {
    data: identitiesData,
    error: identitiesError,
  } =
    await supabase.auth.getUserIdentities()

  if (identitiesError && isTemporaryDependencyFailure(identitiesError)) return applicationRedirect('/auth/error?reason=unavailable')

  if (
    identitiesError ||
    !identitiesData?.identities
  ) {
    return rejectEstablishedSession(supabase)
  }

  const hasGoogleIdentity =
    identitiesData.identities.some(
      (identity) =>
        identity.provider === 'google',
    )

  if (!hasGoogleIdentity) {
    return rejectEstablishedSession(supabase)
  }

  const {
    data: userData,
    error: userError,
  } = await supabase.auth.getUser()

  if (userError && isTemporaryDependencyFailure(userError)) return applicationRedirect('/auth/error?reason=unavailable')

  if (
    userError ||
    !userData.user
  ) {
    return rejectEstablishedSession(supabase)
  }

  if (
    userData.user.id !==
    claimsData.claims.sub
  ) {
    return rejectEstablishedSession(supabase)
  }

  if (!userData.user.email_confirmed_at) {
    return rejectEstablishedSession(supabase)
  }

  const {
    data: profileRole,
    error: profileRoleError,
  } = await supabase.rpc(
    'current_user_role',
  )

  if (profileRoleError) return applicationRedirect('/auth/error?reason=unavailable')

  if (
    profileRoleError ||
    profileRole !== 'customer'
  ) {
    let staffGoogle = !profileRoleError && ['branch_admin', 'super_admin'].includes(profileRole)
    // A pending Branch Admin intentionally has no operational role. Only the
    // existing protected assignment resolver can identify that authenticated user.
    if (!profileRoleError && profileRole === null) {
      try {
        const assignment = await createAdminClient().rpc('get_staff_onboarding_assignment', { p_profile_id: claimsData.claims.sub })
        staffGoogle = !assignment.error && typeof assignment.data === 'string'
      } catch { /* Keep unrelated/unknown failures generic and fail closed. */ }
    }
    return rejectEstablishedSession(supabase, staffGoogle)
  }

  return applicationRedirect(
    '/branch-selection',
  )
}
