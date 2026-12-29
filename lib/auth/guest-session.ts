import 'server-only'

import { cookies } from '@/web/customer-context.mjs'
import { cache } from 'react'

import { createAdminClient } from '../supabase/admin'

export const guestSessionCookieName = 'swiftpress_guest_session'
export const guestTokenCookieName = 'swiftpress_guest_token'
export const guestOrderAnchorCookieName = 'swiftpress_guest_order_anchor'

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const tokenPattern = /^[0-9a-f]{64}$/

const guestCookieOptions = {
  httpOnly: true,
  secure: process.env.NODE_ENV === 'production',
  sameSite: 'lax' as const,
  path: '/guest',
  maxAge: 72 * 60 * 60,
  priority: 'high' as const,
}

export type GuestSessionContext = {
  sessionId: string
  token: string
  branchId: string
  status: 'open' | 'anchored'
  submissionExpiresAt: string
  fallbackExpiresAt: string | null
}

type GuestValidationPayload = {
  session_id?: unknown
  branch_id?: unknown
  status?: unknown
  submission_expires_at?: unknown
  fallback_expires_at?: unknown
}

export async function readGuestCredentials() {
  const store = await cookies()
  const sessionId = store.get(guestSessionCookieName)?.value ?? ''
  const token = store.get(guestTokenCookieName)?.value ?? ''

  if (!uuidPattern.test(sessionId) || !tokenPattern.test(token)) {
    return null
  }

  return { sessionId, token }
}

export async function readGuestOrderAnchor() {
  const store = await cookies()
  const orderId = store.get(guestOrderAnchorCookieName)?.value ?? ''
  return uuidPattern.test(orderId) ? orderId : null
}

export const getGuestSession = cache(async (): Promise<GuestSessionContext | null> => {
  const credentials = await readGuestCredentials()
  if (!credentials) return null

  const { data, error } = await createAdminClient().rpc(
    'validate_guest_access_token',
    {
      p_session_id: credentials.sessionId,
      p_access_token: credentials.token,
    },
  )

  if (error?.code === '28000') return null
  if (error || !data || typeof data !== 'object' || Array.isArray(data)) {
    throw new Error('Guest session verification is temporarily unavailable. Please retry.')
  }

  const payload = data as GuestValidationPayload
  if (
    payload.session_id !== credentials.sessionId ||
    typeof payload.branch_id !== 'string' ||
    !uuidPattern.test(payload.branch_id) ||
    (payload.status !== 'open' && payload.status !== 'anchored') ||
    typeof payload.submission_expires_at !== 'string' ||
    (payload.fallback_expires_at !== null &&
      typeof payload.fallback_expires_at !== 'string')
  ) {
    throw new Error('Guest session verification returned an invalid response. Please retry.')
  }

  return {
    sessionId: credentials.sessionId,
    token: credentials.token,
    branchId: payload.branch_id,
    status: payload.status,
    submissionExpiresAt: payload.submission_expires_at,
    fallbackExpiresAt: payload.fallback_expires_at,
  }
})

export async function setGuestCredentials(sessionId: string, token: string) {
  const store = await cookies()
  store.set(guestOrderAnchorCookieName, '', { ...guestCookieOptions, maxAge: 0 })
  store.set(guestSessionCookieName, sessionId, guestCookieOptions)
  store.set(guestTokenCookieName, token, guestCookieOptions)
}

export async function setGuestOrderAnchor(orderId: string) {
  if (!uuidPattern.test(orderId)) {
    throw new Error('Invalid Guest order anchor.')
  }
  const store = await cookies()
  store.set(guestOrderAnchorCookieName, orderId, guestCookieOptions)
}

export async function clearGuestCredentials() {
  const store = await cookies()
  const expired = { ...guestCookieOptions, maxAge: 0 }
  store.set(guestSessionCookieName, '', expired)
  store.set(guestTokenCookieName, '', expired)
  store.set(guestOrderAnchorCookieName, '', expired)
}
