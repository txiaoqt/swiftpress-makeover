import { NextResponse } from 'next/server'
import { getSiteUrl } from '../../../lib/supabase/config'
import { createClient } from '../../../lib/supabase/server'

const passwordRecoveryCookieName =
  'swiftpress_password_recovery'

function recoveryRedirect(path: string) {
  return NextResponse.redirect(
    new URL(path, getSiteUrl()),
  )
}

export async function GET(request: Request) {
  const requestUrl = new URL(request.url)
  const code = requestUrl.searchParams.get('code')?.trim()

  if (!code) {
    return recoveryRedirect('/forgot-password')
  }

  const supabase = await createClient()

  const { error } =
    await supabase.auth.exchangeCodeForSession(code)

  if (error) {
    return recoveryRedirect('/forgot-password')
  }

  const response = recoveryRedirect('/reset-password')

  response.cookies.set(
    passwordRecoveryCookieName,
    'active',
    {
      httpOnly: true,
      sameSite: 'lax',
      secure: process.env.NODE_ENV === 'production',
      path: '/reset-password',
      maxAge: 10 * 60,
    },
  )

  return response
}