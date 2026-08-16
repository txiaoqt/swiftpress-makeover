import 'server-only'

const canonicalUuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

type AnalyzerOutcome =
  | 'completed'
  | 'failed'
  | 'unsupported'
  | 'in_progress'
  | 'retryable'

type AnalyzerResponse = {
  file_id: string
  analysis_id: string | null
  service_code: string | null
  status: AnalyzerOutcome
  retryable: boolean
  message: string | null
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function isAnalyzerResponse(value: unknown): value is AnalyzerResponse {
  if (!isRecord(value)) return false

  const keys = Object.keys(value).sort()
  const expected = ['analysis_id', 'file_id', 'message', 'retryable', 'service_code', 'status']

  return keys.length === expected.length && keys.every((key, index) => key === expected[index]) &&
    typeof value.file_id === 'string' && canonicalUuidPattern.test(value.file_id) &&
    (typeof value.analysis_id === 'string' ? canonicalUuidPattern.test(value.analysis_id) : value.analysis_id === null) &&
    (typeof value.service_code === 'string' || value.service_code === null) &&
    (value.status === 'completed' || value.status === 'failed' || value.status === 'unsupported' || value.status === 'in_progress' || value.status === 'retryable') &&
    typeof value.retryable === 'boolean' &&
    (typeof value.message === 'string' || value.message === null)
}

function readAnalyzerConfiguration() {
  const configuredUrl = process.env.SWIFTPRESS_FILE_ANALYZER_URL?.trim()
  const sharedSecret = process.env.SWIFTPRESS_AFA_SHARED_SECRET?.trim()
  if (!configuredUrl || !sharedSecret) return null

  try {
    const analysisUrl = new URL(configuredUrl)
    if ((analysisUrl.protocol !== 'http:' && analysisUrl.protocol !== 'https:') || analysisUrl.username || analysisUrl.password || analysisUrl.search || analysisUrl.hash) return null
    analysisUrl.pathname = `${analysisUrl.pathname.replace(/\/+$/, '')}/v1/analyze`
    return { analysisUrl, sharedSecret }
  } catch {
    return null
  }
}

export async function analyzeRegisteredCustomerFile(fileId: string): Promise<{ available: boolean }> {
  if (!canonicalUuidPattern.test(fileId)) return { available: false }
  const configuration = readAnalyzerConfiguration()
  if (!configuration) return { available: false }

  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), 15_000)
  try {
    const response = await fetch(configuration.analysisUrl, {
      method: 'POST',
      cache: 'no-store',
      signal: controller.signal,
      headers: {
        Authorization: `Bearer ${configuration.sharedSecret}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ file_id: fileId }),
    })
    const body: unknown = await response.json().catch(() => null)
    if (!isAnalyzerResponse(body) || body.file_id !== fileId) return { available: false }
    const accepted =
      (response.status === 200 && (body.status === 'completed' || body.status === 'failed') && !body.retryable) ||
      (response.status === 501 && body.status === 'unsupported' && !body.retryable) ||
      (response.status === 409 && body.status === 'in_progress' && body.retryable) ||
      (response.status === 503 && body.status === 'retryable' && body.retryable)
    return { available: accepted }
  } catch {
    return { available: false }
  } finally {
    clearTimeout(timeout)
  }
}
