import 'server-only'

import { parseRegisteredCustomerAnalysisResults } from '../order/registered-customer-analysis-results'
import { createAdminClient } from '../supabase/admin'
import { guestAnalysisObservationState, type GuestAnalysisObservationState } from './guest-analysis-observation'
import { logGuestRpcDiagnostic } from './guest-rpc-diagnostic'

export type GuestAnalysisOverview = {
  submission_id: string
  service_code: 'bw_print' | 'colored_print' | 'book_binding'
  state: GuestAnalysisObservationState
  files: Array<{
    file_id: string
    file_sequence: number
    original_file_name: string
    validation_status: 'pending' | 'valid' | 'invalid'
    analysis: null | {
      status: 'queued' | 'processing' | 'completed' | 'failed'
      total_pages: number | null
    }
  }>
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
const states = ['idle', 'queued', 'processing', 'completed', 'failed']

function record(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function exactKeys(value: Record<string, unknown>, keys: string[]) {
  return Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key))
}

function uuid(value: unknown): value is string {
  return typeof value === 'string' && uuidPattern.test(value)
}

function positiveInteger(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value > 0
}

export function parseGuestAnalysisOverview(value: unknown): GuestAnalysisOverview | null {
  if (!record(value) || !exactKeys(value, ['submission_id', 'service_code', 'state', 'files'])
    || !uuid(value.submission_id) || !Array.isArray(value.files)
    || typeof value.state !== 'string' || !states.includes(value.state)
    || (value.service_code !== 'bw_print' && value.service_code !== 'colored_print' && value.service_code !== 'book_binding')) return null

  const files: GuestAnalysisOverview['files'] = []
  const ids = new Set<string>()
  let previousSequence = 0
  for (const file of value.files) {
    if (!record(file) || !exactKeys(file, ['file_id', 'file_sequence', 'original_file_name', 'validation_status', 'analysis'])
      || !uuid(file.file_id) || ids.has(file.file_id)
      || !positiveInteger(file.file_sequence) || file.file_sequence <= previousSequence
      || typeof file.original_file_name !== 'string' || file.original_file_name.trim() === ''
      || /[\p{Cc}/\\]/u.test(file.original_file_name)
      || (file.validation_status !== 'pending' && file.validation_status !== 'valid' && file.validation_status !== 'invalid')) return null
    let analysis: GuestAnalysisOverview['files'][number]['analysis'] = null
    if (file.analysis !== null) {
      const candidate = file.analysis
      if (!record(candidate) || !exactKeys(candidate, ['status', 'total_pages'])
        || (candidate.status !== 'queued' && candidate.status !== 'processing' && candidate.status !== 'completed' && candidate.status !== 'failed')
        || file.validation_status !== 'valid'
        || (candidate.status === 'completed' ? !positiveInteger(candidate.total_pages) : candidate.total_pages !== null)) return null
      analysis = { status: candidate.status, total_pages: candidate.total_pages as number | null }
    }
    files.push({ file_id: file.file_id, file_sequence: file.file_sequence,
      original_file_name: file.original_file_name, validation_status: file.validation_status, analysis })
    ids.add(file.file_id)
    previousSequence = file.file_sequence
  }
  const state = guestAnalysisObservationState({ files })
  if (state !== value.state) return null
  return { submission_id: value.submission_id, service_code: value.service_code, state, files }
}

// Only a missing additive contract may invoke the historical, expensive reader.
export async function readGuestAnalysisOverview(
  credentials: { sessionId: string; token: string },
  submissionId: string,
  admin = createAdminClient(),
): Promise<{ results: GuestAnalysisOverview | null; errorCode: string | null }> {
  let rpc: 'get_guest_analysis_overview' | 'get_guest_file_analysis_results' = 'get_guest_analysis_overview'
  try {
    const args = { p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: submissionId }
    let response = await admin.rpc(rpc, args)
    if (response.error?.code === 'PGRST202' || response.error?.code === '42883') {
      rpc = 'get_guest_file_analysis_results'
      response = await admin.rpc(rpc, args)
    }
    if (response.error) {
      logGuestRpcDiagnostic({ rpc, stage: 'rpc_error', error: { code: response.error.code }, data: null })
      return { results: null, errorCode: response.error.code || 'RPC_ERROR' }
    }
    let data: unknown = response.data
    if (rpc === 'get_guest_file_analysis_results') {
      const legacy = parseRegisteredCustomerAnalysisResults(data)
      data = legacy ? {
        submission_id: legacy.submission_id, service_code: legacy.service_code,
        state: guestAnalysisObservationState(legacy),
        files: legacy.files.map(file => ({ ...file, analysis: file.analysis
          ? { status: file.analysis.status, total_pages: file.analysis.total_pages } : null })),
      } : null
    }
    const results = parseGuestAnalysisOverview(data)
    if (!results || results.submission_id !== submissionId.toLowerCase()) {
      logGuestRpcDiagnostic({ rpc, stage: results ? 'identity_mismatch' : 'parser_rejection', error: null, data: null })
      return { results: null, errorCode: 'INVALID_RESPONSE' }
    }
    return { results, errorCode: null }
  } catch {
    logGuestRpcDiagnostic({ rpc, stage: 'rpc_error', error: { code: 'NETWORK_ERROR' }, data: null })
    return { results: null, errorCode: 'NETWORK_ERROR' }
  }
}
