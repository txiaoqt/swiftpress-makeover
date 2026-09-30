'use server'

import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import {
  analyzeRegisteredCustomerFile,
  checkRegisteredCustomerAnalyzerReadiness,
  type RegisteredCustomerAnalyzerReadiness,
} from '../../../../../lib/order/registered-customer-analyzer-client'
import {
  parseRegisteredCustomerAnalysisResults,
  type RegisteredCustomerAnalysisResult,
} from '../../../../../lib/order/registered-customer-analysis-results'
import { createAdminClient } from '../../../../../lib/supabase/admin'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

type GuestProceedStatus = 'ready' | 'blocked' | 'failed' | 'unavailable' | 'expired'

export type GuestProceedToAnalysisResult = { status: GuestProceedStatus }
export type GuestAnalysisServiceReadinessResult = {
  status: RegisteredCustomerAnalyzerReadiness | 'expired'
}

function normalizeSubmissionId(value: unknown) {
  return typeof value === 'string' && uuidPattern.test(value) ? value.toLowerCase() : null
}

async function readGuestResults(
  credentials: { sessionId: string; token: string },
  submissionId: string,
): Promise<{ results: RegisteredCustomerAnalysisResult | null; expired: boolean }> {
  const { data, error } = await createAdminClient().rpc('get_guest_file_analysis_results', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_submission_id: submissionId,
  })
  return {
    results: error ? null : parseRegisteredCustomerAnalysisResults(data),
    expired: error?.code === '28000',
  }
}

export async function checkGuestAnalysisServiceReadiness():
Promise<GuestAnalysisServiceReadinessResult> {
  const credentials = await readGuestCredentials()
  if (!credentials) return { status: 'expired' }
  const validation = await createAdminClient().rpc('validate_guest_access_token', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
  })
  if (validation.error || !validation.data) return { status: 'expired' }
  return { status: await checkRegisteredCustomerAnalyzerReadiness() }
}

export async function proceedToGuestAnalysis(
  submissionId: unknown,
): Promise<GuestProceedToAnalysisResult> {
  const normalizedSubmissionId = normalizeSubmissionId(submissionId)
  if (!normalizedSubmissionId) return { status: 'unavailable' }
  const credentials = await readGuestCredentials()
  if (!credentials) return { status: 'expired' }

  const uploadContext = await createAdminClient().rpc('get_guest_upload_context', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_submission_id: normalizedSubmissionId,
  })
  if (uploadContext.error?.code === '28000') return { status: 'expired' }
  if (uploadContext.error || !uploadContext.data || typeof uploadContext.data !== 'object') return { status: 'unavailable' }
  const pendingRemovals = (uploadContext.data as Record<string, unknown>).pending_removals
  if (!Array.isArray(pendingRemovals)) return { status: 'unavailable' }
  if (pendingRemovals.length > 0) return { status: 'blocked' }

  const initialRead = await readGuestResults(credentials, normalizedSubmissionId)
  if (initialRead.expired) return { status: 'expired' }
  const initial = initialRead.results
  if (!initial || initial.submission_id !== normalizedSubmissionId) return { status: 'unavailable' }
  if (!['bw_print', 'colored_print', 'book_binding'].includes(initial.service_code)) return { status: 'blocked' }
  if (initial.files.length === 0 || initial.files.some((file) => file.validation_status !== 'valid')) {
    return { status: 'blocked' }
  }
  if (initial.files.some((file) => file.analysis?.status === 'failed')) return { status: 'failed' }

  const admin = createAdminClient()
  const canonical = await Promise.all(initial.files.map((file) => admin.rpc(
    'get_guest_canonical_preview_artifact',
    {
      p_session_id: credentials.sessionId,
      p_access_token: credentials.token,
      p_file_id: file.file_id,
    },
  )))
  if (canonical.some((result) => result.error || !result.data)) return { status: 'blocked' }

  const starts = await Promise.all(initial.files.map(async (file) => {
    if (file.analysis?.status === 'completed') return true
    const result = await analyzeRegisteredCustomerFile(file.file_id)
    return result.available
  }))
  if (starts.some((available) => !available)) return { status: 'unavailable' }

  const reconciledRead = await readGuestResults(credentials, normalizedSubmissionId)
  if (reconciledRead.expired) return { status: 'expired' }
  const reconciled = reconciledRead.results
  if (!reconciled || reconciled.submission_id !== normalizedSubmissionId || reconciled.service_code !== initial.service_code) {
    return { status: 'unavailable' }
  }
  if (reconciled.files.length === 0 || reconciled.files.some((file) => file.validation_status !== 'valid')) {
    return { status: 'blocked' }
  }
  if (reconciled.files.some((file) => file.analysis?.status === 'failed')) return { status: 'failed' }
  if (reconciled.files.some((file) => file.analysis === null)) return { status: 'unavailable' }
  return { status: 'ready' }
}
