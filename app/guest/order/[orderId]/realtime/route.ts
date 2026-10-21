import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import { guestSignerConfig, guestUuid, mintGuestLease, verifyGuestSigner } from '../../../../../lib/guest/realtime-lease'
import { createAdminClient } from '../../../../../lib/supabase/admin'
import { getSiteUrl } from '../../../../../lib/supabase/config'

export const runtime = 'nodejs'
export const dynamic = 'force-dynamic'

export async function POST(request: Request, context: { params: Promise<{ orderId: string }> }) {
  const reply = (status: number, body: object) => Response.json(body, { status, headers: {
    'Cache-Control': 'no-store, private', 'Pragma': 'no-cache', 'Vary': 'Cookie, Origin',
    'Referrer-Policy': 'no-referrer', 'X-Content-Type-Options': 'nosniff',
  } })
  try {
    // Canonical deployment origin, never a caller-controlled forwarded host.
    if (request.headers.get('origin') !== getSiteUrl() ||
      request.headers.get('sec-fetch-site') !== 'same-origin' ||
      request.headers.get('x-swiftpress-guest-sync') !== '1') return reply(403, { unavailable: true })
    const { orderId } = await context.params
    if (!guestUuid.test(orderId)) return reply(400, { unavailable: true })
    const config = guestSignerConfig()
    if (!config) return reply(503, { unavailable: true })
    const credentials = await readGuestCredentials()
    if (!credentials) return reply(401, { sessionEnded: true })
    const { data, error } = await createAdminClient().rpc('authorize_guest_realtime_lease', {
      p_session_id: credentials.sessionId, p_access_token: credentials.token, p_order_id: orderId,
    })
    if (error) return reply(error.code === '28000' ? 401 : error.code === 'P0002' ? 403 : 503,
      error.code === '28000' ? { sessionEnded: true } : { unavailable: true })
    if (!await verifyGuestSigner(config)) return reply(503, { unavailable: true })
    const lease = mintGuestLease(config, data, credentials.sessionId, orderId)
    return lease ? reply(200, lease) : reply(503, { unavailable: true })
  } catch {
    // Never log cookie, JWT, key material or privileged RPC response/errors.
    return reply(503, { unavailable: true })
  }
}
