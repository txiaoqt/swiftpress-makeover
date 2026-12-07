import { createClient } from '../../../../lib/supabase/server'
import { readCustomerParticipation, customerParticipationResponse } from '../../../../lib/order/customer-participation-request'
export async function POST(request: Request) {
  const body = await readCustomerParticipation(request)
  if (!body) return Response.json({}, {status:400})
  const client = await createClient()
  const {data,error} = await client.auth.getClaims()
  if (error || typeof data?.claims?.sub !== 'string') return Response.json({}, {status:401})
  return customerParticipationResponse(await client.rpc('customer_order_participation', {
    p_submission_id:body.submissionId,p_participant_id:body.participantId,p_generation:body.generation,p_action:body.action,
  }).abortSignal(AbortSignal.timeout(5_000)))
}
