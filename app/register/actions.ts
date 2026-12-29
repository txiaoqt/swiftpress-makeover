'use server'

import { createClient } from '../../lib/supabase/server'
import { getSiteUrl } from '../../lib/supabase/config'

export type RegisterActionState = {
  status: 'idle' | 'error' | 'success'
  message: string
}

function readText(formData: FormData, name: string) {
  const value = formData.get(name)

  return typeof value === 'string' ? value : ''
}

function isValidEmail(value: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)
}

export async function registerAction(
  _previousState: RegisterActionState,
  formData: FormData,
): Promise<RegisterActionState> {
  const fullName = readText(formData, 'fullName').trim()
  const email = readText(formData, 'email').trim().toLowerCase()
  const password = readText(formData, 'password')
  const confirmPassword = readText(formData, 'confirmPassword')

  if (!fullName) {
    return {
      status: 'error',
      message: 'Enter your full name.',
    }
  }

  if (!isValidEmail(email)) {
    return {
      status: 'error',
      message: 'Enter a valid email address.',
    }
  }

  if (password.length < 6) {
    return {
      status: 'error',
      message: 'Password must contain at least 6 characters.',
    }
  }

  if (password !== confirmPassword) {
    return {
      status: 'error',
      message: 'The passwords do not match.',
    }
  }

  const supabase = await createClient()

  const { error } = await supabase.auth.signUp({
    email,
    password,
    options: {
      ...(process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer' && {
        emailRedirectTo: new URL('/login', getSiteUrl()).toString(),
      }),
      data: {
        full_name: fullName,
        swiftpress_account_type: 'customer',
      },
    },
  })

  if (error) {
    return {
      status: 'error',
      message:
        'We could not create the account. Check your details or sign in if you already have an account.',
    }
  }

  return {
    status: 'success',
    message:
      'Account created. Check your email to verify your account, then return to sign in.',
  }
}
