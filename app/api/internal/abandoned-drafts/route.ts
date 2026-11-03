import { timingSafeEqual } from 'node:crypto'
import { runAbandonedDraftCoordinator } from '../../../../lib/files/abandoned-draft-server'

export const runtime = 'nodejs'
export const maxDuration = 30

/** Fixed-coordinator target. No scheduler is installed or activated by this route. */
export async function POST(request: Request) {
  const secret = process.env.SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_SECRET
  if ((process.env.SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED !== 'true' &&
      process.env.SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED !== 'true' &&
      process.env.SWIFTPRESS_FILE_RETENTION_MAINTENANCE_ENABLED !== 'true') || !secret || secret.length < 32) {
    return new Response(null, { status: 404 })
  }
  const expected = Buffer.from(`Bearer ${secret}`)
  const supplied = Buffer.from(request.headers.get('authorization') ?? '')
  if (supplied.length !== expected.length || !timingSafeEqual(supplied, expected)) {
    return new Response(null, { status: 401 })
  }
  // The caller can request one bounded pass, never submit identities or paths.
  if (new URL(request.url).search) return new Response(null, { status: 400 })
  try {
    // pg_net commonly sends an empty JSON object. Read at most two bytes and
    // reject every payload that could carry caller-selected deletion targets.
    if (request.body !== null) {
      const reader = request.body.getReader()
      let body = ''
      let bytes = 0
      while (true) {
        const part = await reader.read()
        if (part.done) break
        bytes += part.value.byteLength
        if (bytes > 2) {
          await reader.cancel()
          return new Response(null, { status: 400 })
        }
        body += new TextDecoder().decode(part.value)
      }
      if (body !== '' && body !== '{}') return new Response(null, { status: 400 })
    }
    const result = await runAbandonedDraftCoordinator()
    return Response.json(result, {
      status: ['unavailable', 'retryable', 'review'].includes(result.status) ? 503 : 200,
      headers: { 'Cache-Control': 'no-store' },
    })
  } catch {
    return Response.json({ status: 'unavailable', files: 0, objects: 0 }, {
      status: 503, headers: { 'Cache-Control': 'no-store' },
    })
  }
}
