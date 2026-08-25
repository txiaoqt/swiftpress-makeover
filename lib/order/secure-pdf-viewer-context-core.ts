export type SecurePdfViewerContext = {
  capabilities: {
    canDownload: boolean
    canExpand: boolean
    canPrint: boolean
  }
  displayFileName: string
  fileId: string
  isDocx: boolean
  role: 'customer' | 'branch_admin'
}

type JsonRecord = Record<string, unknown>

function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export function trustedOriginalFileNameFromProjection(
  projection: unknown,
  fileId: string,
): string | null {
  const files = Array.isArray(projection)
    ? projection
    : isRecord(projection) && Array.isArray(projection.files)
      ? projection.files
      : null
  if (!files) return null

  const file = files.find((value) => (
    isRecord(value) &&
    value.id === fileId &&
    typeof value.original_file_name === 'string' &&
    value.original_file_name.trim().length > 0
  ))
  return isRecord(file) && typeof file.original_file_name === 'string'
    ? file.original_file_name
    : null
}

export function buildSecurePdfViewerContext({
  artifactSource,
  authorized,
  capabilities,
  displayFileName,
  fileId,
  role,
}: {
  artifactSource: 'original_pdf' | 'generated_pdf' | null
  authorized: boolean
  capabilities: SecurePdfViewerContext['capabilities'] | null
  displayFileName: string
  fileId: string
  role: unknown
}): SecurePdfViewerContext | null {
  if (
    !authorized ||
    !artifactSource ||
    !capabilities ||
    (role !== 'customer' && role !== 'branch_admin') ||
    displayFileName.trim().length === 0
  ) return null

  return {
    capabilities,
    displayFileName,
    fileId,
    isDocx: artifactSource === 'generated_pdf',
    role,
  }
}
