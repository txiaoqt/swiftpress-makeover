import 'server-only'

const diagnosticEvent = 'swiftpress_guest_rpc_diagnostic_v1'
const uuidPattern = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi
const emailPattern = /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi
const urlPattern = /https?:\/\/[^\s"']+/gi
const jwtPattern = /\b[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\b/g
const authorizationPattern = /\b(?:Bearer|Basic)\s+[^\s"']+/gi
const secretKeyPattern = /\b(?:sb_(?:secret|publishable)|sk_(?:test|live))_[A-Za-z0-9_-]+\b/g
const guestTokenPattern = /\b[0-9a-f]{64}\b/gi
const providerReferencePattern = /\b(?:pay|cs)_[A-Za-z0-9]+\b/g
const privateFileNamePattern = /\b[^\s"'<>\\/]+\.(?:pdf|docx|png|jpe?g)\b/gi
const storagePathPattern = /\b(?:walk-in|registered)\/[^\s"'<>]+/gi
const windowsPathPattern = /\b[A-Z]:\\[^\r\n"'<>]+/gi

type GuestRpcName =
  | 'get_guest_analysis_overview'
  | 'get_guest_submission'
  | 'get_guest_file_analysis_results'
  | 'get_guest_bw_print_analysis_results'
  | 'get_guest_colored_print_analysis_results'
  | 'get_guest_book_binding_configuration'
  | 'get_guest_bw_print_configuration'
  | 'get_guest_colored_print_configuration'
  | 'get_guest_photo_print_configuration'

type DiagnosticStage = 'rpc_error' | 'parser_rejection' | 'identity_mismatch' | 'service_mismatch'
type ServiceCode = 'book_binding' | 'bw_print' | 'colored_print' | 'photo_print'

function dataType(value: unknown) {
  if (value === null) return 'null'
  if (Array.isArray(value)) return 'array'
  return typeof value === 'object' ? 'object' : typeof value
}

function sanitizedErrorField(value: unknown) {
  if (typeof value !== 'string') return undefined
  return value
    .replace(authorizationPattern, '[redacted-authorization]')
    .replace(jwtPattern, '[redacted-token]')
    .replace(secretKeyPattern, '[redacted-key]')
    .replace(guestTokenPattern, '[redacted-token]')
    .replace(providerReferencePattern, '[redacted-provider-reference]')
    .replace(uuidPattern, '[redacted-uuid]')
    .replace(emailPattern, '[redacted-email]')
    .replace(urlPattern, '[redacted-url]')
    .replace(windowsPathPattern, '[redacted-path]')
    .replace(storagePathPattern, '[redacted-storage-path]')
    .replace(privateFileNamePattern, '[redacted-filename]')
    .slice(0, 1000)
}

function errorRecord(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null
}

export function logGuestRpcDiagnostic(input: {
  rpc: GuestRpcName
  stage: DiagnosticStage
  error: unknown
  data: unknown
  serviceCode?: ServiceCode
}) {
  const error = errorRecord(input.error)
  console.error(diagnosticEvent, {
    event: diagnosticEvent,
    rpc: input.rpc,
    stage: input.stage,
    code: sanitizedErrorField(error?.code),
    message: sanitizedErrorField(error?.message),
    details: sanitizedErrorField(error?.details),
    hint: sanitizedErrorField(error?.hint),
    data_is_null: input.data === null,
    data_type: dataType(input.data),
    ...(input.serviceCode ? { service_code: input.serviceCode } : {}),
  })
}
