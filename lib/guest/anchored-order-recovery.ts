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

export async function recoverAnchoredGuestOrder(session: GuestSessionContext): Promise<AnchoredGuestOrderRecovery | null> {
  if (session.status !== 'anchored') return null
  const orderId = await readGuestOrderAnchor()
  if (!orderId) return null
  const { data, error } = await createAdminClient().rpc('get_guest_order_tracking', {
    p_session_id: session.sessionId,
    p_access_token: session.token,
    p_order_id: orderId,
  })
  if (error || !data || typeof data !== 'object' || Array.isArray(data)) return null
  const payload = data as Record<string, unknown>
  if (
    payload.order_id !== orderId || !uuidPattern.test(orderId) ||
    typeof payload.order_reference !== 'string' || payload.order_reference.trim() === '' ||
    typeof payload.status !== 'string' || !statuses.has(payload.status)
  ) return null
  return { orderId, orderReference: payload.order_reference, status: payload.status as AnchoredGuestOrderRecovery['status'] }
}
