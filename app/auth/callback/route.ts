import { NextResponse } from 'next/server'
import { clearCustomerTransientSessionState } from '../../../lib/auth/customer-session-state'
import { getSiteUrl } from '../../../lib/supabase/config'
import { createClient } from '../../../lib/supabase/server'

function applicationRedirect(path: string) {
  return NextResponse.redirect(
    new URL(path, getSiteUrl()),
  )
}

async function rejectEstablishedSession(
  supabase: Awaited<ReturnType<typeof createClient>>,
) {
  await supabase.auth.signOut({
    scope: 'local',
  })

  return applicationRedirect('/auth/error')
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

  if (
    profileRoleError ||
    profileRole !== 'customer'
  ) {
    return rejectEstablishedSession(supabase)
  }

  return applicationRedirect(
    '/branch-selection',
  )
}