import 'server-only'

const diagnosticEvent = 'swiftpress_registered_order_rpc_diagnostic_v1'
const uuidPattern = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi
const emailPattern = /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi
const urlPattern = /https?:\/\/[^\s"']+/gi
const jwtPattern = /\b[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\b/g
const authorizationPattern = /\b(?:Bearer|Basic)\s+[^\s"']+/gi
const secretKeyPattern = /\b(?:sb_(?:secret|publishable)|sk_(?:test|live))_[A-Za-z0-9_-]+\b/g
const providerReferencePattern = /\b(?:pay|cs)_[A-Za-z0-9]+\b/g
const privateFileNamePattern = /\b[^\s"'<>\\/]+\.(?:pdf|docx)\b/gi
const windowsPathPattern = /\b[A-Z]:\\[^\r\n"'<>]+/gi

type RpcName =
  | 'get_registered_customer_review_service'
  | 'get_registered_customer_file_analysis_results'
  | 'get_registered_customer_colored_print_analysis_results'
  | 'registered_draft_participation'
  | 'set_registered_customer_book_binding_configuration'
  | 'set_registered_customer_bw_print_configuration'
  | 'set_registered_customer_colored_print_configuration'
  | 'get_registered_customer_bw_print_analysis_results'
  | 'calculate_registered_customer_bw_print_cost'
  | 'calculate_registered_customer_colored_print_cost'
  | 'proceed_registered_customer_bw_print_submission'
  | 'proceed_registered_customer_colored_print_submission'
  | 'get_or_create_registered_customer_paymongo_payment'
  | 'confirm_registered_customer_paymongo_payment'
  | 'confirm_paymongo_payment'

type DiagnosticStage = 'rpc_error' | 'parser_rejection'
type ServiceCode = 'bw_print' | 'colored_print'

function dataType(value: unknown) {
  if (value === null) return 'null'
  if (Array.isArray(value)) return 'array'
  if (typeof value === 'object') return 'object'
  if (typeof value === 'string') return 'string'
  if (typeof value === 'number') return 'number'
  if (typeof value === 'boolean') return 'boolean'
  return 'undefined'
}

function sanitizedErrorField(value: unknown) {
  if (typeof value !== 'string') return undefined
  return value
    .replace(authorizationPattern, '[redacted-authorization]')
    .replace(jwtPattern, '[redacted-token]')
    .replace(secretKeyPattern, '[redacted-key]')
    .replace(providerReferencePattern, '[redacted-provider-reference]')
    .replace(uuidPattern, '[redacted-uuid]')
    .replace(emailPattern, '[redacted-email]')
    .replace(urlPattern, '[redacted-url]')
    .replace(windowsPathPattern, '[redacted-path]')
    .replace(privateFileNamePattern, '[redacted-filename]')
    .slice(0, 1000)
}

function errorRecord(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null
}

export function logRegisteredOrderRpcDiagnostic(input: {
  rpc: RpcName
  stage: DiagnosticStage
  error: unknown
  data: unknown
  serviceCode?: ServiceCode
}) {
  const error = errorRecord(input.error)
  const diagnostic = {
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
  }

  console.error(diagnosticEvent, diagnostic)
}
