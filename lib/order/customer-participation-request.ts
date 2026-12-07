/** Bound and validate before either authentication path performs database work. */
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
export async function readCustomerParticipation(request: Request) {
  if (request.headers.get('origin') !== new URL(request.url).origin ||
      request.headers.get('content-type')?.split(';')[0].trim().toLowerCase() !== 'application/json') return null
  const reader = request.body?.getReader()
  if (!reader) return null
  let size = 0, text = ''
  const decoder = new TextDecoder()
  try {
    for (;;) {
      const part = await reader.read()
      if (part.done) break
      size += part.value.byteLength
      if (size > 2048) { await reader.cancel(); return null }
      text += decoder.decode(part.value, { stream: true })
    }
    const value: unknown = JSON.parse(text + decoder.decode())
    if (!value || typeof value !== 'object' || Array.isArray(value)) return null
    const body = value as Record<string, unknown>
    if (Object.keys(body).sort().join(',') !== 'action,generation,participantId,submissionId' ||
        typeof body.submissionId !== 'string' || !uuid.test(body.submissionId) ||
        typeof body.participantId !== 'string' || !uuid.test(body.participantId) ||
        !['join','renew','close'].includes(String(body.action)) ||
        (body.action !== 'join' && (typeof body.generation !== 'string' || !uuid.test(body.generation)))) return null
    return { submissionId: body.submissionId, participantId: body.participantId,
      generation: body.action === 'join' ? null : body.generation as string, action: String(body.action) }
  } catch { return null } finally { reader.releaseLock() }
}
export function customerParticipationResponse(result: { data: unknown; error: { code?: string } | null }) {
  const headers = { 'Cache-Control': 'no-store' }
  if (result.error) return Response.json({}, { headers,
    status: result.error.code === '42501' ? 403 : ['55000','PT409'].includes(result.error.code ?? '') ? 409 : 503 })
  const data = result.data as Record<string, unknown> | null
  if (!data || data.protocol !== 1 || typeof data.generation !== 'string' || !uuid.test(data.generation)) return Response.json({}, {status:503,headers})
  return Response.json({protocol:1,generation:data.generation},{headers})
}
