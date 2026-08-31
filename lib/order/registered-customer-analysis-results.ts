const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

export type RegisteredCustomerAnalysisStatus = 'queued' | 'processing' | 'completed' | 'failed'
export type RegisteredCustomerAnalysisService = 'bw_print' | 'colored_print' | 'book_binding'

export type RegisteredCustomerAnalysisResult = {
  submission_id: string
  service_code: RegisteredCustomerAnalysisService
  files: Array<{
    file_id: string
    file_sequence: number
    original_file_name: string
    validation_status: 'pending' | 'valid' | 'invalid'
    analysis: null | {
      status: RegisteredCustomerAnalysisStatus
      total_pages: number | null
      pages: Array<{
        page_number: number
        tier_code_snapshot: string | null
        tier_name_snapshot: string | null
        has_graphic: boolean
        black_coverage_pct: number
        colored_coverage_pct: number
      }>
    }
  }>
}

type RegisteredCustomerAnalysisPage = NonNullable<
  RegisteredCustomerAnalysisResult['files'][number]['analysis']
>['pages'][number]

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function hasExactlyKeys(value: Record<string, unknown>, expected: string[]) {
  const keys = Object.keys(value).sort()
  return keys.length === expected.length && keys.every((key, index) => key === expected[index])
}

function isUuid(value: unknown): value is string {
  return typeof value === 'string' && uuidPattern.test(value)
}

function isPositiveInteger(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value > 0
}

function parsePage(
  value: unknown,
  serviceCode: RegisteredCustomerAnalysisService,
): RegisteredCustomerAnalysisPage | null {
  if (!isRecord(value) || !hasExactlyKeys(value, ['black_coverage_pct', 'colored_coverage_pct', 'has_graphic', 'page_number', 'tier_code_snapshot', 'tier_name_snapshot'])) return null
  let tierCodeSnapshot: string | null
  let tierNameSnapshot: string | null
  if (
    typeof value.tier_code_snapshot === 'string' &&
    typeof value.tier_name_snapshot === 'string'
  ) {
    tierCodeSnapshot = value.tier_code_snapshot
    tierNameSnapshot = value.tier_name_snapshot
  } else if (
    serviceCode === 'colored_print' &&
    value.tier_code_snapshot === null &&
    value.tier_name_snapshot === null
  ) {
    tierCodeSnapshot = null
    tierNameSnapshot = null
  } else {
    return null
  }
  if (!isPositiveInteger(value.page_number) || typeof value.has_graphic !== 'boolean' || typeof value.black_coverage_pct !== 'number' || !Number.isFinite(value.black_coverage_pct) || typeof value.colored_coverage_pct !== 'number' || !Number.isFinite(value.colored_coverage_pct)) return null
  return {
    page_number: value.page_number,
    tier_code_snapshot: tierCodeSnapshot,
    tier_name_snapshot: tierNameSnapshot,
    has_graphic: value.has_graphic,
    black_coverage_pct: value.black_coverage_pct,
    colored_coverage_pct: value.colored_coverage_pct,
  }
}

function parseAnalysis(value: unknown, serviceCode: RegisteredCustomerAnalysisService) {
  if (value === null) return null
  if (!isRecord(value) || !hasExactlyKeys(value, ['pages', 'status', 'total_pages']) || !Array.isArray(value.pages)) return undefined
  if (value.status !== 'queued' && value.status !== 'processing' && value.status !== 'completed' && value.status !== 'failed') return undefined
  if (value.total_pages !== null && !isPositiveInteger(value.total_pages)) return undefined
  if (value.status === 'completed' ? !isPositiveInteger(value.total_pages) : value.total_pages !== null) return undefined
  const pages: RegisteredCustomerAnalysisPage[] = []
  for (const pageValue of value.pages) {
    const page = parsePage(pageValue, serviceCode)
    if (page === null) return undefined
    pages.push(page)
  }
  if (serviceCode === 'book_binding' && pages.length !== 0) return undefined
  return { status: value.status, total_pages: value.total_pages, pages } as NonNullable<RegisteredCustomerAnalysisResult['files'][number]['analysis']>
}

export function parseRegisteredCustomerAnalysisResults(value: unknown): RegisteredCustomerAnalysisResult | null {
  if (!isRecord(value) || !hasExactlyKeys(value, ['files', 'service_code', 'submission_id']) || !isUuid(value.submission_id) || !Array.isArray(value.files)) return null
  if (value.service_code !== 'bw_print' && value.service_code !== 'colored_print' && value.service_code !== 'book_binding') return null
  const serviceCode: RegisteredCustomerAnalysisService = value.service_code
  const files = value.files.map((file) => {
    if (!isRecord(file) || !hasExactlyKeys(file, ['analysis', 'file_id', 'file_sequence', 'original_file_name', 'validation_status']) || !isUuid(file.file_id) || !isPositiveInteger(file.file_sequence) || typeof file.original_file_name !== 'string' || (file.validation_status !== 'pending' && file.validation_status !== 'valid' && file.validation_status !== 'invalid')) return null
    const analysis = parseAnalysis(file.analysis, serviceCode)
    if (analysis === undefined) return null
    return { file_id: file.file_id, file_sequence: file.file_sequence, original_file_name: file.original_file_name, validation_status: file.validation_status, analysis }
  })
  if (files.some((file) => file === null)) return null
  return { submission_id: value.submission_id, service_code: serviceCode, files: files as RegisteredCustomerAnalysisResult['files'] }
}
