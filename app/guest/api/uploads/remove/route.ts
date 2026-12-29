import { PortalResponse } from '@/web/edge/runtime.mjs'

import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import { cleanupGuestStagedUpload, removeCustomerDraftFile } from '../../../../../lib/order/customer-draft-file-removal'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

function response(status: string, httpStatus = 200) {
  return PortalResponse.json({ status }, {
    status: httpStatus,
    headers: { 'Cache-Control': 'private, no-store' },
  })
}

export async function POST(request: Request) {
  const guest = await readGuestCredentials()
  if (!guest) return response('expired', 401)
  let body: unknown
  try { body = await request.json() } catch { return response('unavailable', 400) }
  if (typeof body !== 'object' || body === null || Array.isArray(body)) {
    return response('unavailable', 400)
  }
  const value = body as Record<string, unknown>
  if (typeof value.submissionId !== 'string' || !uuid.test(value.submissionId)) {
    return response('unavailable', 400)
  }
  let result: string
  if (typeof value.fileId === 'string' && uuid.test(value.fileId) &&
      value.path === undefined) {
    result = await removeCustomerDraftFile({ kind: 'guest', ...guest },
      value.submissionId, value.fileId)
  } else if (typeof value.path === 'string' && value.fileId === undefined) {
    result = await cleanupGuestStagedUpload(guest, value.submissionId,
      value.path, true)
  } else {
    return response('unavailable', 400)
  }
  return response(result, result === 'unavailable' ? 404
    : result === 'protected' ? 409 : result === 'retryable' ? 503 : 200)
}
