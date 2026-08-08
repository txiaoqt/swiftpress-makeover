import { cookies } from 'next/headers'
import { redirect } from 'next/navigation'
import { createClient } from '../supabase/server'

const passwordRecoveryCookieName =
  'swiftpress_password_recovery'

export async function requireRegisteredCustomer() {
  const supabase = await createClient()

  const {
    data: claimsData,
    error: claimsError,
  } = await supabase.auth.getClaims()

  const subject = claimsData?.claims?.sub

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

  if (
    profileRoleError ||
    profileRole !== 'customer'
  ) {
    redirect('/auth/error')
  }

  return {
    supabase,
    customerId: subject,
  }
}