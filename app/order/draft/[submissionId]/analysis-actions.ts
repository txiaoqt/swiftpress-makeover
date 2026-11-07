'use server'

import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import {
  analyzeRegisteredCustomerFile,
  checkRegisteredCustomerAnalyzerReadiness as checkAnalyzerReadiness,
  type RegisteredCustomerAnalyzerReadiness,
} from '../../../../lib/order/registered-customer-analyzer-client'
import {
  parseRegisteredCustomerAnalysisResults,
  type RegisteredCustomerAnalysisResult,
} from '../../../../lib/order/registered-customer-analysis-results'
import { normalizeRegisteredCustomerSubmissionId } from '../../../../lib/order/registered-customer-submission'
import { parseRegisteredCustomerUploadContext } from '../../../../lib/order/registered-customer-upload-context'

export type ProceedToAnalysisResult = {
  status:
    | 'ready'
    | 'blocked'
    | 'unavailable'
}

export type AnalysisServiceReadinessResult = {
  status: RegisteredCustomerAnalyzerReadiness
}

async function readResults(
  submissionId: string,
): Promise<RegisteredCustomerAnalysisResult | null> {
  const { supabase } =
    await requireRegisteredCustomer()

  const { data, error } =
    await supabase.rpc(
      'get_registered_customer_file_analysis_results',
      {
        p_submission_id: submissionId,
      },
    )

  return error
    ? null
    : parseRegisteredCustomerAnalysisResults(
        data,
      )
}

/*
 * Infrastructure-readiness check only.
 *
 * This does not start analysis, change order state,
 * write analysis results, or authorize a submission.
 *
 * The actual Proceed action below remains the
 * authoritative customer/submission/file gate.
 */
export async function checkRegisteredCustomerAnalysisServiceReadiness():
  Promise<AnalysisServiceReadinessResult> {
  await requireRegisteredCustomer()

  const readiness =
    await checkAnalyzerReadiness()

  return {
    status: readiness,
  }
}

export async function proceedToRegisteredCustomerAnalysis(
  submissionId: unknown,
): Promise<ProceedToAnalysisResult> {
  const normalizedSubmissionId =
    normalizeRegisteredCustomerSubmissionId(
      submissionId,
    )

  if (!normalizedSubmissionId) {
    return {
      status: 'unavailable',
    }
  }

  const { supabase: contextClient } = await requireRegisteredCustomer()
  const uploadContextRead = await contextClient.rpc('get_registered_customer_upload_context', {
    p_submission_id: normalizedSubmissionId,
  })
  const uploadContext = uploadContextRead.error ? null : parseRegisteredCustomerUploadContext(
    uploadContextRead.data,
    normalizedSubmissionId,
  )
  if (!uploadContext) return { status: 'unavailable' }
  if (uploadContext.pending_removals.length > 0) return { status: 'blocked' }

  let initial =
    await readResults(
      normalizedSubmissionId,
    )

  if (
    !initial ||
    initial.submission_id !==
      normalizedSubmissionId ||
    (initial.service_code !== 'book_binding' &&
      initial.service_code !== 'bw_print' &&
      initial.service_code !== 'colored_print')
  ) {
    return {
      status: 'unavailable',
    }
  }

  if (
    initial.service_code === 'colored_print' &&
    initial.files.some(
      (file) =>
        file.analysis?.status === 'completed',
    )
  ) {
    const { supabase } = await requireRegisteredCustomer()
    const { error } = await supabase.rpc(
      'requeue_registered_customer_stale_colored_analyses',
      { p_submission_id: normalizedSubmissionId },
    )
    if (error) return { status: 'unavailable' }
    initial = await readResults(normalizedSubmissionId)
    if (!initial || initial.service_code !== 'colored_print') {
      return { status: 'unavailable' }
    }
  }

  if (
    initial.files.length === 0 ||
    initial.files.some(
      (file) =>
        file.validation_status !== 'valid',
    )
  ) {
    return {
      status: 'blocked',
    }
  }

  await Promise.all(
    initial.files.map(async (file) => {
      if (
        file.analysis === null ||
        file.analysis.status === 'queued' ||
        file.analysis.status ===
          'processing'
      ) {
        await analyzeRegisteredCustomerFile(
          file.file_id,
        )
      }
    }),
  )

  const reconciled =
    await readResults(
      normalizedSubmissionId,
    )

  if (
    !reconciled ||
    reconciled.submission_id !==
      normalizedSubmissionId ||
    reconciled.service_code !== initial.service_code
  ) {
    return {
      status: 'unavailable',
    }
  }

  if (
    reconciled.files.length === 0 ||
    reconciled.files.some(
      (file) =>
        file.validation_status !== 'valid',
    )
  ) {
    return {
      status: 'blocked',
    }
  }

  if (
    reconciled.files.some(
      (file) =>
        file.analysis === null,
    )
  ) {
    return {
      status: 'unavailable',
    }
  }

  return {
    status: 'ready',
  }
}

// Return-time / one-shot recovery never admits a previously unrequested file.
export async function recoverRegisteredCustomerAnalysis(submissionId: unknown, queuedOnly = false): Promise<void> {
  const id = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!id) return
  const { supabase } = await requireRegisteredCustomer()
  const response = await supabase.rpc('get_registered_customer_upload_context', { p_submission_id: id })
  const context = response.error ? null : parseRegisteredCustomerUploadContext(response.data, id)
  if (!context || context.pending_removals.length > 0) return
  const results = await readResults(id)
  if (!results || results.submission_id !== id || results.files.length === 0 ||
      results.files.some(file => file.validation_status !== 'valid' || file.analysis?.status === 'failed')) return
  await Promise.all(results.files.filter(file => file.analysis?.status === 'queued' ||
    (!queuedOnly && file.analysis?.status === 'processing')).map(file => analyzeRegisteredCustomerFile(file.file_id)))
}
