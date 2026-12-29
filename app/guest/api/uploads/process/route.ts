import { PortalResponse } from '@/web/edge/runtime.mjs'
import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import { processGuestFile } from '../../../../../lib/guest/file-processing'

export async function POST(request: Request) {
  const credentials = await readGuestCredentials()
  if (!credentials) return PortalResponse.json({ message: 'Walk-in session unavailable.' }, { status: 401 })
  let body: unknown
  try { body = await request.json() } catch { return PortalResponse.json({ message: 'Invalid request.' }, { status: 400 }) }
  const value = body && typeof body === 'object' ? body as Record<string, unknown> : {}
  if (typeof value.submissionId !== 'string' || typeof value.fileId !== 'string') return PortalResponse.json({ message: 'Invalid file request.' }, { status: 400 })
  try {
    return PortalResponse.json(await processGuestFile(credentials, value.submissionId, value.fileId), { headers: { 'Cache-Control': 'private, no-store' } })
  } catch {
    return PortalResponse.json({ message: 'Guest file unavailable. Your session may have ended.' }, { status: 403 })
  }
}
