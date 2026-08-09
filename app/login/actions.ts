'use server'

import { revalidatePath } from 'next/cache'
import { redirect } from 'next/navigation'

import { clearCustomerTransientSessionState } from '../../lib/auth/customer-session-state'
import { createClient } from '../../lib/supabase/server'

export type LoginActionState = {
  status: 'idle' | 'error'
  message: string
}

function readText(formData: FormData, name: string) {
  const value = formData.get(name)

  return typeof value === 'string' ? value : ''
}

function isValidEmail(value: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)
}

export async function loginAction(
  _previousState: LoginActionState,
  formData: FormData,
): Promise<LoginActionState> {
  const email = readText(formData, 'email')
    .trim()
    .toLowerCase()

  const password = readText(
    formData,
    'password',
  )

  if (!isValidEmail(email) || !password) {
    return {
      status: 'error',
      message:
        'Enter your email address and password.',
    }
  }

  const supabase = await createClient()

  const { error } =
    await supabase.auth.signInWithPassword({
      email,
      password,
    })

  if (error) {
    return {
      status: 'error',
      message:
        'Unable to sign in. Check your email and password and make sure your email has been verified.',
    }
  }

  await clearCustomerTransientSessionState()

  revalidatePath('/', 'layout')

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
    await supabase.auth.signOut({
      scope: 'local',
    })

    return {
      status: 'error',
      message:
        'Unable to sign in. Check your email and password and make sure your email has been verified.',
    }
  }

  redirect('/branch-selection')
}