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
import { parseRegisteredCustomerUploadContext, type RegisteredCustomerUploadContext } from '../../../../lib/order/registered-customer-upload-context'
import { admitAnalysisFiles } from '../../../../lib/order/analysis-admission'
import { readWithRecovery } from '../../../../lib/backend/read-recovery'

export type ProceedToAnalysisResult = {
  status:
    | 'ready'
    | 'blocked'
    | 'unavailable'
  reconciliationPending?: boolean
  admittedContext?: RegisteredCustomerUploadContext
}

export type AnalysisServiceReadinessResult = {
  status: RegisteredCustomerAnalyzerReadiness
}

async function readResults(
  submissionId: string,
  supabase: Awaited<ReturnType<typeof requireRegisteredCustomer>>['supabase'],
): Promise<RegisteredCustomerAnalysisResult | null> {
  const { data, error } =
    await readWithRecovery('get_registered_customer_file_analysis_results', () => supabase.rpc(
      'get_registered_customer_file_analysis_results',
      {
        p_submission_id: submissionId,
      },
    ))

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
export async function checkRegisteredCustomerAnalysisServiceReadiness(expectedCustomerId?: string):
  Promise<AnalysisServiceReadinessResult> {
  const { customerId } = await requireRegisteredCustomer()
  if (expectedCustomerId !== undefined && expectedCustomerId !== customerId) return { status: 'unavailable' }

  const readiness =
    await checkAnalyzerReadiness()

  return {
    status: readiness,
  }
}

export async function proceedToRegisteredCustomerAnalysis(
  submissionId: unknown,
  expectedCustomerId?: string,
  firstDocumentId?: string,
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

  const { supabase: contextClient, customerId } = await requireRegisteredCustomer()
  if (expectedCustomerId !== undefined && expectedCustomerId !== customerId) return { status: 'unavailable' }
  const [uploadContextRead, results] = await Promise.all([
    readWithRecovery('get_registered_customer_upload_context', () => contextClient.rpc('get_registered_customer_upload_context', {
      p_submission_id: normalizedSubmissionId,
    })),
    readResults(normalizedSubmissionId, contextClient),
  ])
  const uploadContext = uploadContextRead.error ? null : parseRegisteredCustomerUploadContext(
    uploadContextRead.data,
    normalizedSubmissionId,
  )
  if (!uploadContext) return { status: 'unavailable' }
  if (uploadContext.pending_removals.length > 0) return { status: 'blocked' }

  let initial = results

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

  if (initial.files.length === 0 || initial.files.some(file => file.validation_status !== 'valid')) {
    return { status: 'blocked' }
  }

  // The inline upload handoff can only start a single, still-idle document.
  // Both independent protected projections must agree after validation.
  if (firstDocumentId !== undefined && (
    !expectedCustomerId || initial.service_code !== uploadContext.service_code ||
    uploadContext.files.length !== 1 || uploadContext.files[0].id !== firstDocumentId ||
    uploadContext.files[0].validation_status !== 'valid' ||
    initial.files.length !== 1 || initial.files[0].file_id !== firstDocumentId ||
    initial.files[0].analysis !== null
  )) return { status: 'blocked' }

  // Persist missing request identities before stale-result reconciliation or
  // external dispatch. A canceled stale check must not strand a new sibling.
  if (!await admitAnalysisFiles('registered', initial.files.filter(file => file.analysis === null).map(file => file.file_id))) {
    return { status: 'unavailable' }
  }

  if (
    initial.service_code === 'colored_print' &&
    initial.files.some(
      (file) =>
        file.analysis?.status === 'completed',
    )
  ) {
    const { data: requeued, error } = await contextClient.rpc(
      'requeue_registered_customer_stale_colored_analyses',
      { p_submission_id: normalizedSubmissionId },
    )
    if (error) return { status: 'unavailable', reconciliationPending: true }
    if (!Number.isSafeInteger(requeued) || requeued < 0) return { status: 'unavailable', reconciliationPending: true }
    if (requeued > 0) {
      initial = await readResults(normalizedSubmissionId, contextClient)
      if (!initial || initial.submission_id !== normalizedSubmissionId || initial.service_code !== 'colored_print') {
        return { status: 'unavailable' }
      }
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

  const dispatched = await Promise.all(initial.files.map(async file => {
      if (
        file.analysis === null ||
        file.analysis.status === 'queued' ||
        file.analysis.status ===
          'processing'
      ) {
        return analyzeRegisteredCustomerFile(file.file_id)
      }
  }))

  // The single-file path already verified the live draft and persisted its queue
  // identity. A confirmed dispatch can return that snapshot to the scoped observer.
  // Uncertain responses and multi-file dispatch still reconcile below.
  if (firstDocumentId !== undefined && dispatched[0]?.dispatched) {
    return { status: 'ready', admittedContext: uploadContext }
  }

  const reconciled =
    await readResults(
      normalizedSubmissionId,
      contextClient,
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
    (firstDocumentId !== undefined &&
      (reconciled.files.length !== 1 || reconciled.files[0].file_id !== firstDocumentId)) ||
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
    ...(firstDocumentId !== undefined ? { admittedContext: uploadContext } : {}),
  }
}

// Existing identities remain authoritative. A validated auto-analysis request
// interrupted before admission is revalidated through the complete Proceed gate.
export async function recoverRegisteredCustomerAnalysis(submissionId: unknown, queuedOnly = false, reconcileCompleted = false, expectedCustomerId?: string):
  Promise<boolean | void | { reconciliationPending: boolean; changed?: boolean }> {
  const id = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!id) return
  const { supabase, customerId } = await requireRegisteredCustomer()
  if (expectedCustomerId !== undefined && expectedCustomerId !== customerId) return
  const response = await supabase.rpc('get_registered_customer_upload_context', { p_submission_id: id })
  const context = response.error ? null : parseRegisteredCustomerUploadContext(response.data, id)
  if (!context || context.pending_removals.length > 0) return
  let results = await readResults(id, supabase)
  if (!results || results.submission_id !== id || results.files.length === 0 ||
      results.files.some(file => file.validation_status !== 'valid' || file.analysis?.status === 'failed')) return
  const missing = results.files.some(file => file.analysis === null)
  if (!queuedOnly && missing) {
    const result = await proceedToRegisteredCustomerAnalysis(id, expectedCustomerId)
    if (result.reconciliationPending) return { reconciliationPending: true }
    return missing && result.status === 'ready'
  }
  let changed = false
  if (results.service_code === 'colored_print' && results.files.some(file => file.analysis?.status === 'completed') &&
      (reconcileCompleted || results.files.some(file => file.analysis?.status === 'queued' || file.analysis?.status === 'processing'))) {
    // Reconcile only this existing request. In particular a queued-only delivery
    // check must never enter Proceed and admit unrelated missing identities.
    const { data: requeued, error } = await supabase.rpc('requeue_registered_customer_stale_colored_analyses', {
      p_submission_id: id,
    })
    if (error || !Number.isSafeInteger(requeued) || requeued < 0) return { reconciliationPending: true }
    changed = requeued > 0
    if (changed) {
      results = await readResults(id, supabase)
      if (!results || results.submission_id !== id || results.service_code !== 'colored_print' || results.files.length === 0 ||
          results.files.some(file => file.validation_status !== 'valid' || file.analysis?.status === 'failed')) {
        return { reconciliationPending: true }
      }
    }
  }
  await Promise.all(results.files.filter(file => file.analysis?.status === 'queued' ||
    (!queuedOnly && file.analysis?.status === 'processing')).map(file => analyzeRegisteredCustomerFile(file.file_id)))
  if (reconcileCompleted || changed) return { reconciliationPending: false, changed }
}
