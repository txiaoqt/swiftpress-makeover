'use server'

import { getGuestSession } from '../../../../../lib/auth/guest-session'
import { createAdminClient } from '../../../../../lib/supabase/admin'

export async function cancelGuestActiveOrderAction(submissionId: unknown): Promise<{ status: 'accepted' | 'already_canceled' | 'protected' | 'unavailable' }> {
  if (typeof submissionId !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(submissionId)) return { status: 'unavailable' }
  const session = await getGuestSession()
  if (!session) return { status: 'unavailable' }
  const { data, error } = await createAdminClient().rpc('request_customer_order_cancellation', {
    p_submission_id: submissionId, p_guest_session_id: session.sessionId,
  }).abortSignal(AbortSignal.timeout(5_000))
  if (error || !['accepted', 'already_canceled', 'protected'].includes(data)) return { status: 'unavailable' }
  return { status: data }
}
