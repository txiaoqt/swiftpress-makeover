import { PortalResponse } from '@/web/edge/runtime.mjs'

import { readGuestCredentials } from '../../../../../../../lib/auth/guest-session'
import { unifiedFileSetKey } from '../../../../../../../lib/order/unified-order-state'
import { readGuestAnalysisOverview } from '../../../../../../../lib/guest/guest-analysis-overview'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const headers = { 'Cache-Control': 'private, no-store' }

export async function GET(
  _request: Request,
  { params }: { params: Promise<{ submissionId: string }> },
) {
  const { submissionId } = await params
  if (!uuidPattern.test(submissionId)) {
    return PortalResponse.json({ state: 'idle' }, { status: 400, headers })
  }
  const credentials = await readGuestCredentials()
  if (!credentials) return PortalResponse.json({ state: 'expired' }, { status: 401, headers })
  const { results, errorCode } = await readGuestAnalysisOverview(credentials, submissionId)
  if (errorCode === '28000') return PortalResponse.json({ state: 'expired' }, { status: 401, headers })
  if (errorCode === 'P0002') return PortalResponse.json({ state: 'idle' }, { status: 404, headers })
  if (errorCode || !results) {
    return PortalResponse.json({ status: 'unavailable' }, { status: 503, headers })
  }
  return PortalResponse.json({ state: results.state, fileSet: unifiedFileSetKey(results.files.map(file => ({ id: file.file_id }))) }, { headers })
}
