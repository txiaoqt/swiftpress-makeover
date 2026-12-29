import { createClient } from '@/lib/supabase/client'
import { createClient as createSupabaseClient } from '@supabase/supabase-js'
import { getSupabasePublicConfig } from '@/lib/supabase/config'
import { boundedProviderFetch } from '@/lib/backend/bounded-fetch'
import { isTemporaryDependencyFailure } from '@/lib/backend/rpc-failure'
import { completeLogin } from './login-session.mjs'
import { router } from './nav.jsx'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const failure = (message) => ({ status: 'error', message })
const unavailable = 'Sign-in verification is temporarily unavailable. Please try again.'
const denied = 'Unable to sign in. Use an account assigned to this portal.'
const onboarding = 'Unable to complete Branch Admin onboarding. Contact your Super Admin.'

export async function loginAction(_previousState, formData) {
  const input = formData.get('email')
  const email = typeof input === 'string' ? input.trim().toLowerCase() : ''
  const password = formData.get('password')
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || typeof password !== 'string' || !password) {
    return failure('Enter your email address and password.')
  }

  const client = createClient()
  const { url, publishableKey } = getSupabasePublicConfig()
  const expectedRole = process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL
  const candidate = createSupabaseClient(url, publishableKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
      storageKey: 'swiftpress-' + expectedRole + '-candidate-' + crypto.randomUUID(),
    },
    global: { fetch: boundedProviderFetch() },
  })
  let session
  let installed = false
  async function reject(message) {
    try {
      if (!installed) {
        await candidate.auth.signOut({ scope: 'local' })
        return failure(message)
      }
      // A different session may have replaced this one in another tab.
      const current = await client.auth.getSession()
      if (session?.access_token && current.data.session?.access_token === session.access_token) {
        const { error } = await client.auth.signOut({ scope: 'local' })
        if (error) return failure('Unable to confirm sign-out. Please try signing out again.')
      }
    } catch {
      return failure('Unable to confirm sign-out. Please try signing out again.')
    }
    return failure(message)
  }

  try {
    const { data, error } = await candidate.auth.signInWithPassword({ email, password })
    if (error) {
      return failure(
        isTemporaryDependencyFailure(error)
          ? unavailable
          : 'Unable to sign in. Check your email and password and make sure your email has been verified.',
      )
    }
    session = data.session
    if (!session?.user?.id || session.user.id !== data.user?.id) return reject(denied)

    const { data: role, error: roleError } = await candidate.rpc('current_user_role')
    if (roleError) return reject('SwiftPress could not check your profile. Please try again.')
    if (role !== expectedRole && !(expectedRole === 'branch_admin' && role === null)) return reject(denied)
    let branchId = null
    if (role === 'branch_admin') {
      const branch = await candidate.rpc('current_branch_id')
      if (branch.error) return reject('Your branch could not be checked. Please try again.')
      if (typeof branch.data !== 'string' || !uuid.test(branch.data)) {
        return reject('Unable to sign in. This Branch Admin account does not have a valid branch assignment.')
      }
      branchId = branch.data
    }

    const active = await client.auth.setSession({
      access_token: session.access_token,
      refresh_token: session.refresh_token,
    })
    if (active.error || !active.data.session || active.data.user?.id !== session.user.id) {
      return reject(unavailable)
    }
    session = active.data.session
    installed = true

    // The worker clears transient cookies and verifies staff onboarding.
    const completed = await completeLogin(session.user.id, role, branchId)
    const staff = role === null || role === 'branch_admin'
    if (completed?.ok !== true) {
      if (completed?.temporary) return reject(unavailable)
      return reject(staff ? onboarding : denied)
    }
    if (staff) {
      const [authority, assignment] = await Promise.all([
        client.rpc('current_user_role'),
        client.rpc('current_branch_id'),
      ])
      if (authority.error || assignment.error) {
        return reject('Branch verification is temporarily unavailable. Please try again.')
      }
      if (
        authority.data !== 'branch_admin' || typeof assignment.data !== 'string' ||
        !uuid.test(assignment.data) || (branchId !== null && assignment.data !== branchId)
      ) {
        return reject(onboarding)
      }
    }
    const current = await client.auth.getSession()
    if (current.data.session?.access_token !== session.access_token) {
      return failure('Your session changed. Please sign in again.')
    }
    router.replace(staff ? '/staff' : role === 'customer' ? '/branch-selection' : '/super-admin')
    return { status: 'idle', message: '' }
  } catch (error) {
    if (!session) return failure(unavailable)
    return reject(isTemporaryDependencyFailure(error) ? unavailable : denied)
  }
}
