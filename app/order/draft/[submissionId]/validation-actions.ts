'use server'

import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { readWithRecovery } from '../../../../lib/backend/read-recovery'
import {
  parseRegisteredCustomerUploadContext,
  shouldRequestRegisteredCustomerFileValidation,
  type RegisteredCustomerFileValidationStatus,
  type RegisteredCustomerUploadContext,
} from '../../../../lib/order/registered-customer-upload-context'
import { normalizeRegisteredCustomerSubmissionId } from '../../../../lib/order/registered-customer-submission'
import { validateRegisteredCustomerFile } from '../../../../lib/order/registered-customer-validator-client'
import { checkRegisteredCustomerAnalyzerReadiness } from '../../../../lib/order/registered-customer-analyzer-client'
import { proceedToRegisteredCustomerAnalysis } from './analysis-actions'

const canonicalUuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

export type RegisteredCustomerValidationActionResult = {
  status: RegisteredCustomerFileValidationStatus | 'unavailable'
  validatedFiles?: Array<{ id: string }>
  analysisAdmitted?: boolean
  admittedContext?: RegisteredCustomerUploadContext
}

export async function requestRegisteredCustomerFileValidation(
  submissionId: unknown,
  fileId: unknown,
  autoAnalyzeFor?: string,
): Promise<RegisteredCustomerValidationActionResult> {
  const normalizedSubmissionId =
    normalizeRegisteredCustomerSubmissionId(submissionId)
  const normalizedFileId =
    typeof fileId === 'string'
      ? fileId.trim().toLowerCase()
      : null
  const canonicalFileId =
    normalizedFileId &&
    canonicalUuidPattern.test(normalizedFileId)
      ? normalizedFileId
      : null

  if (!normalizedSubmissionId || !canonicalFileId) {
    return { status: 'unavailable' }
  }

  const { supabase, customerId } = await requireRegisteredCustomer()
  if (autoAnalyzeFor != null && autoAnalyzeFor !== customerId) return { status: 'unavailable' }
  const readContext = () => readWithRecovery(
    'get_registered_customer_upload_context', () => supabase.rpc(
      'get_registered_customer_upload_context',
      { p_submission_id: normalizedSubmissionId },
    ),
  )
  const { data, error } = await readContext()

  if (error) {
    return { status: 'unavailable' }
  }

  const context = parseRegisteredCustomerUploadContext(
    data,
    normalizedSubmissionId,
  )
  const requestedFile = context?.files.find(
    (file) => file.id === canonicalFileId,
  )

  if (!context || !requestedFile) {
    return { status: 'unavailable' }
  }

  if (!shouldRequestRegisteredCustomerFileValidation(context, requestedFile)) {
    return { status: requestedFile.validation_status }
  }

  const firstDocument = !!autoAnalyzeFor && context.files.length === 1 &&
    requestedFile.validation_status === 'pending' && !context.pending_removals.length &&
    ['bw_print', 'colored_print', 'book_binding'].includes(context.service_code)
  const [validatorResult, readiness] = await Promise.all([
    validateRegisteredCustomerFile(canonicalFileId),
    firstDocument ? checkRegisteredCustomerAnalyzerReadiness() : null,
  ])

  if (!validatorResult.available) {
    return { status: 'unavailable' }
  }

  if (validatorResult.status === 'valid' && readiness === 'ready') {
    // Proceed re-reads the authorized upload context and analysis together.
    // Never infer admission from a validator response or retry a lost write.
    const admission = await proceedToRegisteredCustomerAnalysis(
      normalizedSubmissionId, customerId, canonicalFileId,
    )
    if (admission.status === 'ready') return {
      status: 'valid', analysisAdmitted: true, admittedContext: admission.admittedContext,
    }
    if (admission.status === 'unavailable') return { status: 'unavailable' }
  }

  // CR-10: a trusted validator response already names this authorized file.
  // Photo must never block its screen update on a redundant second context RPC.
  // The subsequent server render still determines whether the file is valid
  // and whether any quotation may be offered for payment.
  if (context.service_code === 'photo_print') {
    return { status: validatorResult.status }
  }

  const { data: refreshedData, error: refreshedError } =
    await readContext()

  if (refreshedError) {
    return { status: 'unavailable' }
  }

  const refreshedContext = parseRegisteredCustomerUploadContext(
    refreshedData,
    normalizedSubmissionId,
  )
  const refreshedFile = refreshedContext?.files.find(
    (file) => file.id === canonicalFileId,
  )

  if (!refreshedFile) {
    return { status: 'unavailable' }
  }

  if (validatorResult.status === 'pending') {
    return { status: 'pending' }
  }

  if (refreshedFile.validation_status !== validatorResult.status) return { status: 'unavailable' }
  // Reuse the confirmed projection for the handoff only. Admission still
  // authorizes the customer and checks the live draft before dispatch.
  if (refreshedContext && refreshedContext.service_code === context.service_code &&
      ['bw_print', 'colored_print', 'book_binding'].includes(context.service_code) &&
      !refreshedContext.pending_removals.length &&
      refreshedContext.files.every(file => file.validation_status === 'valid')) {
    return { status: 'valid', validatedFiles: refreshedContext.files.map(({ id }) => ({ id })) }
  }
  return { status: validatorResult.status }
}
