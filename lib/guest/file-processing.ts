import 'server-only'

import { validateRegisteredCustomerFile } from '../order/registered-customer-validator-client'
import { analyzeRegisteredCustomerFile } from '../order/registered-customer-analyzer-client'
import { createAdminClient } from '../supabase/admin'

export type GuestProcessingResult = {
  status: 'valid' | 'invalid' | 'pending' | 'unavailable'
  retryable: boolean
  message: string
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const documentServices = new Set(['bw_print', 'colored_print', 'book_binding'])

// The shared Registered client keeps its existing available=true semantics.
// Guest progression instead consumes the protected, authoritative file state.
export async function processGuestFile(
  credentials: { sessionId: string; token: string },
  submissionId: string,
  fileId: string,
): Promise<GuestProcessingResult> {
  if (!uuid.test(submissionId) || !uuid.test(fileId)) throw new Error('Invalid Guest file request.')
  const admin = createAdminClient()
  const args = { p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: submissionId }
  async function readOwnedFile() {
    const result = await admin.rpc('get_guest_upload_context', args)
    if (result.error || !result.data || typeof result.data !== 'object') throw new Error('Guest file unavailable. Your session may have ended.')
    const context = result.data as Record<string, unknown>
    const files = Array.isArray(context.files) ? context.files : []
    const file = files.find((entry) => entry && typeof entry === 'object' && entry.id === fileId) as Record<string, unknown> | undefined
    if (!file || context.submission_id !== submissionId) throw new Error('Guest file unavailable.')
    return { file, service: context.service_code }
  }
  const before = await readOwnedFile() // Ownership is checked before invoking compute.
  const validation = before.file.validation_status === 'invalid'
    ? { available: true }
    : await validateRegisteredCustomerFile(fileId)
  const { file, service } = await readOwnedFile() // Expiry fails closed, including after compute.
  if (file.validation_status === 'invalid') return { status: 'invalid', retryable: false, message: 'This file did not pass validation. Please upload a supported replacement.' }
  if (!validation.available) return { status: 'unavailable', retryable: true, message: 'File checking is temporarily unavailable. Retry shortly.' }
  if (file.validation_status !== 'valid') return { status: 'pending', retryable: true, message: 'Your file is still being checked. We will retry, or you can retry manually.' }
  if (documentServices.has(String(service))) {
    // A valid document must also have a resolvable canonical artifact before AFA.
    const canonical = await admin.rpc('get_guest_canonical_preview_artifact', {
      p_session_id: credentials.sessionId, p_access_token: credentials.token, p_file_id: fileId,
    })
    if (canonical.error || !canonical.data) return { status: 'pending', retryable: true, message: 'Preparing your PDF preview. Please retry shortly.' }
    const analysis = await analyzeRegisteredCustomerFile(fileId)
    if (!analysis.available) return { status: 'valid', retryable: true, message: 'File validation passed. Document analysis is temporarily unavailable; retry to start it.' }
  }
  // Photo is validation-only: it never calls an analyzer.
  return { status: 'valid', retryable: false, message: service === 'photo_print' ? 'Image validation passed. Continue to Photo Print configuration.' : 'File validation passed. Continue to document analysis.' }
}
