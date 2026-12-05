import { cache } from 'react'
import { cookies } from 'next/headers'
import { redirect } from 'next/navigation'
import { createClient } from '../supabase/server'

const passwordRecoveryCookieName =
  'swiftpress_password_recovery'

// Cache only within one React server request; never share positive authority across requests.
export const requireRegisteredCustomer = cache(async () => {
  const supabase = await createClient()

  const {
    data: claimsData,
    error: claimsError,
  } = await supabase.auth.getClaims()

  const subject = claimsData?.claims?.sub

  if (claimsError && (claimsError.status === 0 || (claimsError.status ?? 0) >= 500 || claimsError.name === 'AuthRetryableFetchError')) {
    throw new Error('Session verification is temporarily unavailable. Please retry.')
  }

  if (
    claimsError ||
    typeof subject !== 'string' ||
    subject.trim().length === 0
  ) {
    redirect('/login')
  }

  const cookieStore = await cookies()
  const recoveryMarker =
    cookieStore.get(passwordRecoveryCookieName)?.value

  if (recoveryMarker) {
    redirect('/reset-password')
  }

  const {
    data: profileRole,
    error: profileRoleError,
  } = await supabase.rpc(
    'current_user_role',
  )

  if (profileRoleError) throw new Error('Customer access could not be checked. Please retry when the service is available.')
  if (profileRole !== 'customer') {
    redirect('/auth/error')
  }

  return {
    supabase,
    customerId: subject,
  }
})
