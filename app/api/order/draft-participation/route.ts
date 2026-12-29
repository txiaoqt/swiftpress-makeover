import { PortalResponse } from '@/web/edge/runtime.mjs'
import { createClient } from '../../../../lib/supabase/server'
import { logRegisteredOrderRpcDiagnostic } from '../../../../lib/order/registered-order-rpc-diagnostic'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export async function POST(request: Request) {
  const reply = (body: object, status: number) => PortalResponse.json(body, {
    status, headers: { 'Cache-Control': 'no-store' },
  })
  if (process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED !== 'true') return reply({}, 404)
  if (request.headers.get('origin') !== new URL(request.url).origin ||
      request.headers.get('content-type')?.split(';')[0].trim().toLowerCase() !== 'application/json') return reply({}, 403)
  if (Number(request.headers.get('content-length') ?? 0) > 2048) return reply({}, 413)
  let body: unknown
  const reader = request.body?.getReader()
  if (!reader) return reply({}, 400)
  try {
    let size = 0, text = ''
    const decoder = new TextDecoder()
    for (;;) {
      const chunk = await reader.read()
      if (chunk.done) break
      size += chunk.value.byteLength
      if (size > 2048) { await reader.cancel(); return reply({}, 413) }
      text += decoder.decode(chunk.value, { stream: true })
    }
    body = JSON.parse(text + decoder.decode())
  } catch { return reply({}, 400) }
  finally { reader.releaseLock() }
  if (!body || typeof body !== 'object' || Array.isArray(body)) return reply({}, 400)
  const value = body as Record<string, unknown>
  if (Object.keys(value).sort().join(',') !== 'action,generation,participantId,submissionId' ||
      typeof value.submissionId !== 'string' || !uuid.test(value.submissionId) ||
      typeof value.participantId !== 'string' || !uuid.test(value.participantId) ||
      !['join', 'renew', 'close'].includes(String(value.action)) ||
      (value.action !== 'join' && (typeof value.generation !== 'string' || !uuid.test(value.generation)))) {
    return reply({}, 400)
  }
  const supabase = await createClient()
  const { data: claims, error: authError } = await supabase.auth.getClaims()
  if (authError || typeof claims?.claims?.sub !== 'string') return reply({}, 401)
  const { data, error } = await supabase.rpc('registered_draft_participation', {
    p_submission_id: value.submissionId, p_participant_id: value.participantId,
    p_generation: value.action === 'join' ? null : value.generation, p_action: value.action,
  }).abortSignal(AbortSignal.timeout(5_000))
  if (error) {
    logRegisteredOrderRpcDiagnostic({ rpc: 'registered_draft_participation', stage: 'rpc_error', error: { code: error.code }, data: null })
    return reply({}, error.code === '42501' ? 403 :
      ['55000', 'PT409'].includes(error.code) ? 409 : 503)
  }
  if (!data || data.protocol !== 1 || typeof data.generation !== 'string' || !uuid.test(data.generation)) return reply({}, 503)
  return reply({ protocol: 1, generation: data.generation }, 200)
}
