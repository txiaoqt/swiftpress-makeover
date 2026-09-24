import { NextResponse } from 'next/server'

import { readGuestCredentials } from '../../../../../../../lib/auth/guest-session'
import { guestAnalysisObservationState } from '../../../../../../../lib/guest/guest-analysis-observation'
import { parseRegisteredCustomerAnalysisResults } from '../../../../../../../lib/order/registered-customer-analysis-results'
import { createAdminClient } from '../../../../../../../lib/supabase/admin'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const headers = { 'Cache-Control': 'private, no-store' }

export async function GET(
  _request: Request,
  { params }: { params: Promise<{ submissionId: string }> },
) {
  const { submissionId } = await params
  if (!uuidPattern.test(submissionId)) {
    return NextResponse.json({ state: 'idle' }, { status: 400, headers })
  }
  const credentials = await readGuestCredentials()
  if (!credentials) return NextResponse.json({ state: 'expired' }, { status: 401, headers })
  const { data, error } = await createAdminClient().rpc('get_guest_file_analysis_results', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_submission_id: submissionId,
  })
  if (error?.code === '28000') return NextResponse.json({ state: 'expired' }, { status: 401, headers })
  const results = error ? null : parseRegisteredCustomerAnalysisResults(data)
  if (
    !results
    || results.submission_id !== submissionId.toLowerCase()
    || !['bw_print', 'colored_print', 'book_binding'].includes(results.service_code)
  ) {
    return NextResponse.json({ state: 'idle' }, { status: 404, headers })
  }
  return NextResponse.json({ state: guestAnalysisObservationState(results) }, { headers })
}
