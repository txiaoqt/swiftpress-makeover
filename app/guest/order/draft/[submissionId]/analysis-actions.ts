'use server'

import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import {
  analyzeRegisteredCustomerFile,
  checkRegisteredCustomerAnalyzerReadiness,
  type RegisteredCustomerAnalyzerReadiness,
} from '../../../../../lib/order/registered-customer-analyzer-client'
import { readGuestAnalysisOverview } from '../../../../../lib/guest/guest-analysis-overview'
import { createAdminClient } from '../../../../../lib/supabase/admin'
import { admitAnalysisFiles } from '../../../../../lib/order/analysis-admission'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

type GuestProceedStatus = 'ready' | 'blocked' | 'failed' | 'unavailable' | 'expired'

export type GuestProceedToAnalysisResult = { status: GuestProceedStatus }
export type GuestAnalysisServiceReadinessResult = {
  status: RegisteredCustomerAnalyzerReadiness | 'expired'
}

function normalizeSubmissionId(value: unknown) {
  return typeof value === 'string' && uuidPattern.test(value) ? value.toLowerCase() : null
}

export async function checkGuestAnalysisServiceReadiness():
Promise<GuestAnalysisServiceReadinessResult> {
  const credentials = await readGuestCredentials()
  if (!credentials) return { status: 'expired' }
  const validation = await createAdminClient().rpc('validate_guest_access_token', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
  })
  if (validation.error) return { status: validation.error.code === '28000' ? 'expired' : 'unavailable' }
  if (!validation.data) return { status: 'expired' }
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
  const uploadData = uploadContext.data as Record<string, unknown>
  const pendingRemovals = uploadData.pending_removals
  if (!Array.isArray(pendingRemovals)) return { status: 'unavailable' }
  const serviceCode = uploadData.service_code
  if (typeof serviceCode !== 'string') return { status: 'unavailable' }
  if (pendingRemovals.length > 0) return { status: 'blocked' }
  if (!['bw_print', 'colored_print', 'book_binding'].includes(serviceCode)) return { status: 'blocked' }

  const initialRead = await readGuestAnalysisOverview(credentials, normalizedSubmissionId)
  if (initialRead.errorCode === '28000') return { status: 'expired' }
  const initial = initialRead.results
  if (!initial || initial.submission_id !== normalizedSubmissionId || initial.service_code !== serviceCode) {
    return { status: 'unavailable' }
  }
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

  if (!await admitAnalysisFiles('guest', initial.files.filter(file => file.analysis === null).map(file => file.file_id))) {
    return { status: 'unavailable' }
  }

  await Promise.all(initial.files.map(async (file) => {
    if (file.analysis?.status === 'completed') return true
    const result = await analyzeRegisteredCustomerFile(file.file_id)
    return result.available
  }))
  // A lost dispatch reply is not proof of failed admission. Read persisted
  // identities even when the external request could not be confirmed.
  const reconciledRead = await readGuestAnalysisOverview(credentials, normalizedSubmissionId)
  if (reconciledRead.errorCode === '28000') return { status: 'expired' }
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

export async function recoverGuestAnalysis(submissionId: unknown, queuedOnly = false): Promise<boolean | void> {
  const id = normalizeSubmissionId(submissionId)
  if (!id) return
  const credentials = await readGuestCredentials()
  if (!credentials) return
  const read = await createAdminClient().rpc('get_guest_upload_context', {
    p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: id,
  })
  if (read.error || !read.data || typeof read.data !== 'object') return
  const context = read.data as Record<string, unknown>
  if (!Array.isArray(context.pending_removals) || context.pending_removals.length > 0 ||
      !['bw_print', 'colored_print', 'book_binding'].includes(String(context.service_code))) return
  const overview = await readGuestAnalysisOverview(credentials, id)
  const results = overview.results
  if (overview.errorCode || !results || results.submission_id !== id || results.service_code !== context.service_code || results.files.length === 0 ||
      results.files.some(file => file.validation_status !== 'valid' || file.analysis?.status === 'failed')) return
  if (!queuedOnly && results.files.some(file => file.analysis === null)) {
    return (await proceedToGuestAnalysis(id)).status === 'ready'
  }
  await Promise.all(results.files.filter(file => file.analysis?.status === 'queued' ||
    (!queuedOnly && file.analysis?.status === 'processing')).map(file => analyzeRegisteredCustomerFile(file.file_id)))
}
