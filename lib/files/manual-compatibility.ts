import { parseManagedUpload } from './managed-upload'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/
const services = ['bw_print', 'colored_print', 'book_binding', 'photo_print'] as const
function record(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === 'object' && !Array.isArray(value)
}
function exact(value: Record<string, unknown>, keys: string[]) {
  return Object.keys(value).sort().join(',') === keys.sort().join(',')
}
function instant(value: unknown): value is string {
  return typeof value === 'string' && /T.*(?:Z|[+-]\d\d:\d\d)$/.test(value) && Number.isFinite(Date.parse(value))
}

/** RPC responses only. None of these predicates supplies database authority. */
export function parseManualUpload(value: unknown, submissionId: string, branchId: string) {
  if (!uuid.test(submissionId) || !uuid.test(branchId)) return null
  return parseManagedUpload(value, submissionId, branchId)
}

export function parseManualLink(value: unknown, submissionId: string, branchId: string) {
  if (!record(value) || !exact(value, ['protocol', 'capability_id', 'submission_id', 'branch_id',
    'generation', 'file_sequence', 'token', 'database_now', 'expires_at', 'revoked_at']) ||
    value.protocol !== 1 || value.submission_id !== submissionId || value.branch_id !== branchId ||
    ![value.capability_id, value.generation, submissionId, branchId].every(v => typeof v === 'string' && uuid.test(v)) ||
    !Number.isSafeInteger(value.file_sequence) || Number(value.file_sequence) < 1 ||
    typeof value.token !== 'string' || !/^[0-9a-f]{64}$/.test(value.token) || value.revoked_at !== null ||
    !instant(value.database_now) || !instant(value.expires_at) || Date.parse(value.expires_at) <= Date.parse(value.database_now)) return null
  return value
}

export function parseManualRegistration(value: unknown, submissionId: string, recovered = false) {
  if (!record(value) || !exact(value, ['protocol', 'submission_id', 'file_id']) || value.protocol !== 1 ||
    value.submission_id !== submissionId || !uuid.test(submissionId) ||
    !(recovered && value.file_id === null) && (typeof value.file_id !== 'string' || !uuid.test(value.file_id))) return null
  return value
}

/** Exact completion deadline, independent of Guest retention and abandonment.
 * Even a due, write-clear result is eligibility only: no deletion authority. */
export function parseCompletedManualEligibility(value: unknown, orderId: string, fileId: string) {
  if (!record(value) || !exact(value, ['protocol', 'order_id', 'file_id', 'submission_id', 'branch_id',
    'order_origin', 'customer_id', 'guest_session_id', 'service_code', 'order_status', 'completed_at',
    'eligible_at', 'database_now', 'retention_due', 'writes_clear', 'physical_deletion_authorized']) ||
    value.protocol !== 1 || value.order_id !== orderId || value.file_id !== fileId ||
    ![orderId, fileId, value.submission_id, value.branch_id].every(v => typeof v === 'string' && uuid.test(v)) ||
    value.order_origin !== 'staff_initiated' || value.customer_id !== null || value.guest_session_id !== null ||
    !services.some(service => service === value.service_code) || value.order_status !== 'completed' ||
    !instant(value.completed_at) || !instant(value.eligible_at) || !instant(value.database_now) ||
    Date.parse(value.eligible_at) !== Date.parse(value.completed_at) + 3_600_000 ||
    typeof value.retention_due !== 'boolean' || typeof value.writes_clear !== 'boolean' ||
    value.retention_due !== (Date.parse(value.database_now) >= Date.parse(value.eligible_at)) ||
    value.physical_deletion_authorized !== false) return null
  return value
}
