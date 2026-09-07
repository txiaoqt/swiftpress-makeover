import 'server-only'

const canonicalUuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

type ValidatorResponse = {
  file_id: string
  status: 'pending' | 'valid' | 'invalid'
  retryable: boolean
  message: string | null
}

export type RegisteredCustomerValidatorResult =
  | {
      available: true
      status: ValidatorResponse['status']
    }
  | { available: false }

function isRecord(
  value: unknown,
): value is Record<string, unknown> {
  return (
    typeof value === 'object' &&
    value !== null &&
    !Array.isArray(value)
  )
}

function isValidatorResponse(
  value: unknown,
): value is ValidatorResponse {
  if (!isRecord(value)) {
    return false
  }

  const keys = Object.keys(value).sort()
  const expectedKeys = [
    'file_id',
    'message',
    'retryable',
    'status',
  ]

  return (
    keys.length === expectedKeys.length &&
    keys.every((key, index) => key === expectedKeys[index]) &&
    typeof value.file_id === 'string' &&
    canonicalUuidPattern.test(value.file_id) &&
    (value.status === 'pending' ||
      value.status === 'valid' ||
      value.status === 'invalid') &&
    typeof value.retryable === 'boolean' &&
    (typeof value.message === 'string' ||
      value.message === null)
  )
}

function readValidatorConfiguration() {
  const configuredUrl =
    process.env.SWIFTPRESS_FILE_VALIDATOR_URL?.trim()
  const sharedSecret =
    process.env.SWIFTPRESS_VALIDATOR_SHARED_SECRET?.trim()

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

    baseUrl.pathname = `${baseUrl.pathname.replace(
      /\/+$/,
      '',
    )}/v1/validate`

    return {
      validationUrl: baseUrl,
      sharedSecret,
    }
  } catch {
    return null
  }
}

export async function validateRegisteredCustomerFile(
  fileId: string,
): Promise<RegisteredCustomerValidatorResult> {
  if (!canonicalUuidPattern.test(fileId)) {
    return { available: false }
  }

  const configuration = readValidatorConfiguration()

  if (!configuration) {
    return { available: false }
  }

  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), 75_000)

  try {
    const response = await fetch(configuration.validationUrl, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${configuration.sharedSecret}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ file_id: fileId }),
      cache: 'no-store',
      signal: controller.signal,
    })

    let body: unknown

    try {
      body = await response.json()
    } catch {
      return { available: false }
    }

    if (
      !isValidatorResponse(body) ||
      body.file_id !== fileId
    ) {
      return { available: false }
    }

    if (
      response.status === 200 &&
      (body.status === 'valid' || body.status === 'invalid') &&
      !body.retryable
    ) {
      return { available: true, status: body.status }
    }

    if (
      response.status === 503 &&
      body.status === 'pending' &&
      body.retryable
    ) {
      return { available: true, status: body.status }
    }

    return { available: false }
  } catch {
    return { available: false }
  } finally {
    clearTimeout(timeout)
  }
}
