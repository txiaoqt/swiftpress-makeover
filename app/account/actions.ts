'use server'

import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { sendPasswordResetInstructions } from '../../lib/auth/password-recovery'

export type ChangePasswordActionState = {
  status: 'idle' | 'error' | 'success'
  message: string
}

export async function requestAuthenticatedPasswordResetAction(
  _previousState: ChangePasswordActionState,
  _formData: FormData,
): Promise<ChangePasswordActionState> {
  void _previousState
  void _formData

  const { supabase } = await requireRegisteredCustomer()
  const { data: { user }, error: userError } = await supabase.auth.getUser()
  const email = user?.email?.trim().toLowerCase()

  if (userError || !email) {
    return {
      status: 'error',
      message: 'SwiftPress could not verify your account email. Please try again.',
    }
  }

  const { error: resetError } = await sendPasswordResetInstructions(email)

  if (resetError) {
    return {
      status: 'error',
      message: 'SwiftPress could not send reset instructions. Please try again.',
    }
  }

  return {
    status: 'success',
    message: 'We sent password reset instructions to your account email.',
  }
}
