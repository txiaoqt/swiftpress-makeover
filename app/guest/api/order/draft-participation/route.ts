import { getGuestSession } from '../../../../../lib/auth/guest-session'
import { createAdminClient } from '../../../../../lib/supabase/admin'
import { readCustomerParticipation, customerParticipationResponse } from '../../../../../lib/order/customer-participation-request'
export async function POST(request: Request) {
  const body = await readCustomerParticipation(request)
  if (!body) return Response.json({}, {status:400})
  const session = await getGuestSession()
  if (!session) return Response.json({}, {status:401})
  return customerParticipationResponse(await createAdminClient().rpc('customer_order_participation', {
    p_submission_id:body.submissionId,p_participant_id:body.participantId,p_generation:body.generation,
    p_action:body.action,p_guest_session_id:session.sessionId,
  }).abortSignal(AbortSignal.timeout(5_000)))
}
