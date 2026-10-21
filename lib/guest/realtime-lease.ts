import 'server-only'

import { createPrivateKey, createPublicKey, randomUUID, sign } from 'node:crypto'

export const guestRealtimeRole = 'swiftpress_guest_realtime'
export const guestTopic = (orderId: string) => `swiftpress:guest:order:${orderId}`
export const guestUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

/** No legacy secret, service key or application credential is a signing fallback. */
export function guestSignerConfig(env = process.env) {
  if (env.SWIFTPRESS_GUEST_REALTIME_ENABLED !== 'true') return null
  try {
    const url = new URL(env.NEXT_PUBLIC_SUPABASE_URL ?? '')
    const issuer = `${url.origin}/auth/v1`
    if (url.protocol !== 'https:' || url.pathname !== '/' || url.search || url.hash ||
      url.username || url.password || env.SWIFTPRESS_GUEST_REALTIME_ISSUER !== issuer) return null
    const kid = env.SWIFTPRESS_GUEST_REALTIME_KEY_ID
    if (!kid || !guestUuid.test(kid)) return null
    const key = createPrivateKey(env.SWIFTPRESS_GUEST_REALTIME_PRIVATE_KEY ?? '')
    if (key.asymmetricKeyType !== 'ec' || key.asymmetricKeyDetails?.namedCurve !== 'prime256v1') return null
    return { key, kid, issuer, jwksUrl: `${issuer}/.well-known/jwks.json` }
  } catch { return null }
}

/** Check the configured key against the project's advertised trusted public keys.
 * The provider must additionally be verified by actual Realtime acceptance before activation.
 */
export async function verifyGuestSigner(config: NonNullable<ReturnType<typeof guestSignerConfig>>) {
  const response = await fetch(config.jwksUrl, { cache: 'no-store', signal: AbortSignal.timeout(5_000) })
  if (!response.ok) return false
  const body = await response.json()
  const local = createPublicKey(config.key).export({ format: 'jwk' })
  return Array.isArray(body?.keys) && body.keys.some((key: Record<string, unknown>) =>
    key.kid === config.kid && key.kty === 'EC' && key.crv === 'P-256' &&
    key.alg === 'ES256' && key.x === local.x && key.y === local.y &&
    (key.use === undefined || key.use === 'sig'))
}

export function mintGuestLease(config: NonNullable<ReturnType<typeof guestSignerConfig>>,
  data: unknown, sessionId: string, orderId: string, now = Date.now()) {
  if (!data || typeof data !== 'object' || Array.isArray(data)) return null
  const value = data as Record<string, unknown>
  const iat = Math.floor(now / 1000)
  const expiry = typeof value.expires_at === 'string' ? Date.parse(value.expires_at) : NaN
  const exp = Math.min(iat + 60, Math.floor(expiry / 1000))
  if (value.contract_version !== 1 || value.session_id !== sessionId || value.order_id !== orderId ||
    !guestUuid.test(sessionId) || !guestUuid.test(orderId) || value.issuer !== config.issuer ||
    typeof value.session_binding !== 'string' || !/^[0-9a-f]{64}$/.test(value.session_binding) ||
    !Number.isFinite(exp) || exp - iat < 10) return null
  const encode = (value: unknown) => Buffer.from(JSON.stringify(value)).toString('base64url')
  const input = `${encode({ alg: 'ES256', typ: 'JWT', kid: config.kid })}.${encode({
    iss: config.issuer, aud: 'authenticated', sub: randomUUID(), role: guestRealtimeRole,
    scope: 'guest_order_v1', guest_session_id: sessionId, guest_order_id: orderId,
    guest_session_binding: value.session_binding, iat, nbf: iat, exp,
  })}`
  const signature = sign('sha256', Buffer.from(input), { key: config.key, dsaEncoding: 'ieee-p1363' })
  return { token: `${input}.${signature.toString('base64url')}`, topic: guestTopic(orderId), expiresAt: exp * 1000 }
}
