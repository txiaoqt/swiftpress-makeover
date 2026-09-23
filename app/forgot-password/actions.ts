'use server'

import { sendPasswordResetInstructions } from '../../lib/auth/password-recovery'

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

  await sendPasswordResetInstructions(email)

  return {
    status: 'success',
    message: recoveryRequestMessage,
  }
}
