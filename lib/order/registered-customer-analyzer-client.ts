import 'server-only'

const canonicalUuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

type AnalyzerOutcome =
  | 'queued'
  | 'completed'
  | 'failed'
  | 'unsupported'
  | 'in_progress'
  | 'retryable'
  | 'canceled'

export type RegisteredCustomerAnalyzerReadiness =
  | 'ready'
  | 'warming'
  | 'unavailable'

type AnalyzerResponse = {
  file_id: string
  analysis_id: string | null
  service_code: string | null
  status: AnalyzerOutcome
  retryable: boolean
  message: string | null
}

type AnalyzerConfiguration = {
  analysisUrl: URL
  healthUrl: URL
  sharedSecret: string
}

function isRecord(
  value: unknown,
): value is Record<string, unknown> {
  return (
    typeof value === 'object' &&
    value !== null &&
    !Array.isArray(value)
  )
}

function isAnalyzerResponse(
  value: unknown,
): value is AnalyzerResponse {
  if (!isRecord(value)) {
    return false
  }

  const keys = Object.keys(value).sort()
  const expected = [
    'analysis_id',
    'file_id',
    'message',
    'retryable',
    'service_code',
    'status',
  ]

  return (
    keys.length === expected.length &&
    keys.every(
      (key, index) => key === expected[index],
    ) &&
    typeof value.file_id === 'string' &&
    canonicalUuidPattern.test(value.file_id) &&
    (typeof value.analysis_id === 'string'
      ? canonicalUuidPattern.test(value.analysis_id)
      : value.analysis_id === null) &&
    (typeof value.service_code === 'string' ||
      value.service_code === null) &&
    (value.status === 'queued' ||
      value.status === 'completed' ||
      value.status === 'failed' ||
      value.status === 'unsupported' ||
      value.status === 'in_progress' ||
      value.status === 'retryable' ||
      value.status === 'canceled') &&
    typeof value.retryable === 'boolean' &&
    (typeof value.message === 'string' ||
      value.message === null)
  )
}

function readAnalyzerConfiguration():
  | AnalyzerConfiguration
  | null {
  const configuredUrl =
    process.env.SWIFTPRESS_FILE_ANALYZER_URL?.trim()
  const sharedSecret =
    process.env.SWIFTPRESS_AFA_SHARED_SECRET?.trim()

  if (!configuredUrl || !sharedSecret) {
    return null
  }

  try {
    const baseUrl = new URL(configuredUrl)

    if (
      (baseUrl.protocol !== 'http:' &&
        baseUrl.protocol !== 'https:') ||
      baseUrl.username ||
      baseUrl.password ||
      baseUrl.search ||
      baseUrl.hash
    ) {
      return null
    }

    const basePath =
      baseUrl.pathname.replace(/\/+$/, '')

    const analysisUrl = new URL(
      baseUrl.toString(),
    )
    analysisUrl.pathname =
      `${basePath}/v1/analyze`

    const healthUrl = new URL(
      baseUrl.toString(),
    )
    healthUrl.pathname =
      `${basePath}/healthz`

    return {
      analysisUrl,
      healthUrl,
      sharedSecret,
    }
  } catch {
    return null
  }
}

export async function checkRegisteredCustomerAnalyzerReadiness():
  Promise<RegisteredCustomerAnalyzerReadiness> {
  const configuration =
    readAnalyzerConfiguration()

  if (!configuration) {
    return 'unavailable'
  }

  const controller = new AbortController()
  const timeout = setTimeout(
    () => controller.abort(),
    4_000,
  )

  try {
    const response = await fetch(
      configuration.healthUrl,
      {
        method: 'GET',
        cache: 'no-store',
        signal: controller.signal,
        headers: {
          Accept: 'application/json',
        },
      },
    )

    if (!response.ok) {
      return response.status >= 500
        ? 'warming'
        : 'unavailable'
    }

    const body: unknown =
      await response.json().catch(() => null)

    if (
      !isRecord(body) ||
      body.status !== 'ok'
    ) {
      return 'warming'
    }

    return 'ready'
  } catch {
    /*
     * A sleeping or restarting processor may not
     * answer before this intentionally short check
     * expires. The browser can safely retry through
     * the authenticated server action.
     */
    return 'warming'
  } finally {
    clearTimeout(timeout)
  }
}

export async function analyzeRegisteredCustomerFile(
  fileId: string,
): Promise<{ available: boolean; dispatched?: boolean }> {
  if (!canonicalUuidPattern.test(fileId)) {
    return { available: false }
  }

  const configuration =
    readAnalyzerConfiguration()

  if (!configuration) {
    return { available: false }
  }

  const controller = new AbortController()
  const timeout = setTimeout(
    () => controller.abort(),
    15_000,
  )

  try {
    const response = await fetch(
      configuration.analysisUrl,
      {
        method: 'POST',
        cache: 'no-store',
        signal: controller.signal,
        headers: {
          Authorization:
            `Bearer ${configuration.sharedSecret}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          file_id: fileId,
        }),
      },
    )

    const body: unknown =
      await response.json().catch(() => null)

    if (
      !isAnalyzerResponse(body) ||
      body.file_id !== fileId
    ) {
      return { available: false }
    }

    const accepted =
      (response.status === 202 &&
        body.status === 'queued' &&
        !body.retryable) ||
      (response.status === 200 &&
        (body.status === 'completed' ||
          body.status === 'failed' ||
          body.status === 'canceled') &&
        !body.retryable) ||
      (response.status === 501 &&
        body.status === 'unsupported' &&
        !body.retryable) ||
      (response.status === 409 &&
        body.status === 'in_progress' &&
        body.retryable) ||
      (response.status === 503 &&
        body.status === 'retryable' &&
        body.retryable)

    return {
      available: accepted,
      ...(accepted && response.status === 202 && body.analysis_id !== null ? { dispatched: true } : {}),
    }
  } catch {
    return {
      available: false,
    }
  } finally {
    clearTimeout(timeout)
  }
}
