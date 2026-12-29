'use server'

import { isTemporaryDependencyFailure } from '../../lib/backend/rpc-failure'
import { cookies } from '@/web/customer-context.mjs'
import { redirect } from '@/web/nav'
import { createClient } from '../../lib/supabase/server'

const passwordRecoveryCookieName =
  'swiftpress_password_recovery'

export type ResetPasswordActionState = {
  status: 'idle' | 'error' | 'success'
  message: string
}

function readText(formData: FormData, name: string) {
  const value = formData.get(name)

  return typeof value === 'string' ? value : ''
}

export async function resetPasswordAction(
  _previousState: ResetPasswordActionState,
  formData: FormData,
): Promise<ResetPasswordActionState> {
  const cookieStore = await cookies()

  const recoveryMarker =
    cookieStore.get(passwordRecoveryCookieName)?.value

  if (recoveryMarker !== 'active') {
    return {
      status: 'error',
      message:
        'Your password recovery session is missing or expired. Request a new password reset link.',
    }
  }

  const password = readText(formData, 'password')
  const confirmPassword = readText(
    formData,
    'confirmPassword',
  )

  if (password.length < 6) {
    return {
      status: 'error',
      message:
        'Password must contain at least 6 characters.',
    }
  }

  if (password !== confirmPassword) {
    return {
      status: 'error',
      message: 'The passwords do not match.',
    }
  }

  const supabase = await createClient()

  const { data: claimsData, error: claimsError } =
    await supabase.auth.getClaims()

  if (claimsError && isTemporaryDependencyFailure(claimsError)) return { status: 'error', message: 'Your recovery session could not be checked right now. Please retry.' }

  if (
    claimsError ||
    !claimsData?.claims?.sub
  ) {
    return {
      status: 'error',
      message:
        'Your password recovery session is missing or expired. Request a new password reset link.',
    }
  }

  const { error: updateError } =
    await supabase.auth.updateUser({
      password,
    })

  if (updateError) {
    return {
      status: 'error',
      message:
        'We could not update your password. Request a new password reset link and try again.',
    }
  }

  return {
    status: 'success',
    message:
      'Your password was updated successfully.',
  }
}

export async function finishPasswordRecoveryAction() {
  const cookieStore = await cookies()
  const supabase = await createClient()

  cookieStore.delete(passwordRecoveryCookieName)

  const { error } =
    await supabase.auth.signOut({
      scope: 'local',
    })

  if (error) {
    throw new Error(
      'Unable to end the password recovery session.',
    )
  }

  redirect('/login')
}