'use server'

import { revalidatePath } from 'next/cache'
import { redirect } from 'next/navigation'

import { clearCustomerTransientSessionState } from '../../lib/auth/customer-session-state'
import { createClient } from '../../lib/supabase/server'

export type LoginActionState = {
  status: 'idle' | 'error'
  message: string
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function readText(formData: FormData, name: string) {
  const value = formData.get(name)

  return typeof value === 'string' ? value : ''
}

function isValidEmail(value: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)
}

async function rejectAuthenticatedSession(
  supabase: Awaited<ReturnType<typeof createClient>>,
  message: string,
): Promise<LoginActionState> {
  await supabase.auth.signOut({
    scope: 'local',
  })

  return {
    status: 'error',
    message,
  }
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
      message: 'Enter your email address and password.',
    }
  }

  const supabase = await createClient()

  const { error: signInError } =
    await supabase.auth.signInWithPassword({
      email,
      password,
    })

  if (signInError) {
    return {
      status: 'error',
      message:
        'Unable to sign in. Check your email and password and make sure your email has been verified.',
    }
  }

  /*
   * Remove customer-only transient cookies left by a previous browser
   * session. This does not grant or remove any authorization role.
   */
  await clearCustomerTransientSessionState()

  const {
    data: profileRole,
    error: profileRoleError,
  } = await supabase.rpc(
    'current_user_role',
  )

  if (profileRoleError || !profileRole) {
    return rejectAuthenticatedSession(
      supabase,
      'Unable to sign in. This account does not have an active SwiftPress profile.',
    )
  }

  revalidatePath('/', 'layout')

  if (profileRole === 'customer') {
    redirect('/branch-selection')
  }

  if (profileRole === 'branch_admin') {
    const {
      data: branchId,
      error: branchError,
    } = await supabase.rpc(
      'current_branch_id',
    )

    if (
      branchError ||
      typeof branchId !== 'string' ||
      !uuidPattern.test(branchId)
    ) {
      return rejectAuthenticatedSession(
        supabase,
        'Unable to sign in. This Branch Admin account does not have a valid branch assignment.',
      )
    }

    redirect('/staff/book-binding')
  }

  if (profileRole === 'super_admin') {
    /*
     * Shared authentication recognizes the Super Admin role.
     *
     * The full Super Admin application area is intentionally deferred
     * from the current Registered-Customer Book Binding QA milestone.
     * Do not invent a temporary Super Admin destination.
     *
     * Fail closed until the approved Super Admin application route
     * exists.
     */
    return rejectAuthenticatedSession(
      supabase,
      'Super Admin access is not available in the current implementation yet.',
    )
  }

  return rejectAuthenticatedSession(
    supabase,
    'Unable to sign in. This account is not authorized for SwiftPress.',
  )
}