'use server'

import { cookies } from '@/web/customer-context.mjs'
import { redirect } from '@/web/nav'

import { createClient } from '../../../lib/supabase/server'

const passwordRecoveryCookieName =
  'swiftpress_password_recovery'

function readText(
  formData: FormData,
  name: string,
) {
  const value = formData.get(name)

  return typeof value === 'string'
    ? value
    : ''
}

export async function continuePasswordRecoveryAction(
  formData: FormData,
) {
  const tokenHash =
    readText(formData, 'tokenHash').trim()

  if (
    !tokenHash ||
    tokenHash.length > 2048
  ) {
    redirect('/forgot-password')
  }

  const supabase = await createClient()

  const { data, error } =
    await supabase.auth.verifyOtp({
      token_hash: tokenHash,
      type: 'recovery',
    })

  if (
    error ||
    !data.user ||
    !data.session
  ) {
    redirect('/forgot-password')
  }

  const portal = process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL
  if (portal) {
    const { data: role, error: roleError } = await supabase.rpc('current_user_role')
    if (roleError || role !== portal) {
      await supabase.auth.signOut({ scope: 'local' })
      redirect('/auth/error')
    }
  }

  const cookieStore = await cookies()

  cookieStore.set(
    passwordRecoveryCookieName,
    'active',
    {
      httpOnly: true,
      sameSite: 'lax',
      secure:
        process.env.NODE_ENV ===
        'production',
      path: '/',
      maxAge: 10 * 60,
    },
  )

  redirect('/reset-password')
}
