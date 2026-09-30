import 'server-only'

import {
  readGuestOrderAnchor,
  type GuestSessionContext,
} from '../auth/guest-session'
import { createAdminClient } from '../supabase/admin'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const statuses = new Set(['pending', 'confirmed', 'processing', 'ready_for_claiming'])

export type AnchoredGuestOrderRecovery = {
  orderId: string
  orderReference: string
  status: 'pending' | 'confirmed' | 'processing' | 'ready_for_claiming'
}

function parseTracking(value: unknown, expectedOrderId?: string): AnchoredGuestOrderRecovery | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const payload = value as Record<string, unknown>
  if (
    typeof payload.order_id !== 'string' || !uuidPattern.test(payload.order_id) ||
    (expectedOrderId !== undefined && payload.order_id !== expectedOrderId) ||
    typeof payload.order_reference !== 'string' || payload.order_reference.trim() === '' ||
    typeof payload.status !== 'string' || !statuses.has(payload.status)
  ) return null
  return {
    orderId: payload.order_id,
    orderReference: payload.order_reference,
    status: payload.status as AnchoredGuestOrderRecovery['status'],
  }
}

export async function recoverAnchoredGuestOrder(session: GuestSessionContext): Promise<AnchoredGuestOrderRecovery | null> {
  if (session.status !== 'anchored') return null
  const orderId = await readGuestOrderAnchor()
  const admin = createAdminClient()
  if (orderId && uuidPattern.test(orderId)) {
    const anchored = await admin.rpc('get_guest_order_tracking', {
      p_session_id: session.sessionId,
      p_access_token: session.token,
      p_order_id: orderId,
    })
    if (!anchored.error) {
      const parsed = parseTracking(anchored.data, orderId)
      if (parsed) return parsed
    }
  }
  const recovered = await admin.rpc('recover_guest_canonical_order', {
    p_session_id: session.sessionId,
    p_access_token: session.token,
  })
  return recovered.error ? null : parseTracking(recovered.data)
}
