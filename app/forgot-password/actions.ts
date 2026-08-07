'use server'

import { getSiteUrl } from '../../lib/supabase/config'
import { createClient } from '../../lib/supabase/server'

export type ForgotPasswordActionState = {
  status: 'idle' | 'error' | 'success'
  message: string
}

const recoveryRequestMessage =
  'If a SwiftPress account exists for that email, a password reset link will be sent.'

function readText(formData: FormData, name: string) {
  const value = formData.get(name)

  return typeof value === 'string' ? value : ''
}

function isValidEmail(value: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)
}

export async function requestPasswordResetAction(
  _previousState: ForgotPasswordActionState,
  formData: FormData,
): Promise<ForgotPasswordActionState> {
  const email = readText(formData, 'email')
    .trim()
    .toLowerCase()

  if (!isValidEmail(email)) {
    return {
      status: 'error',
      message: 'Enter a valid email address.',
    }
  }

  const supabase = await createClient()
  const redirectTo = new URL(
    '/auth/recovery',
    getSiteUrl(),
  ).toString()

  const { error } =
    await supabase.auth.resetPasswordForEmail(email, {
      redirectTo,
    })

  if (error) {
    return {
      status: 'success',
      message: recoveryRequestMessage,
    }
  }

  return {
    status: 'success',
    message: recoveryRequestMessage,
  }
}