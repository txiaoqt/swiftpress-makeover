'use server'

import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import {
  parseRegisteredCustomerUploadContext,
  shouldRequestRegisteredCustomerFileValidation,
  type RegisteredCustomerFileValidationStatus,
} from '../../../../lib/order/registered-customer-upload-context'
import { normalizeRegisteredCustomerSubmissionId } from '../../../../lib/order/registered-customer-submission'
import { validateRegisteredCustomerFile } from '../../../../lib/order/registered-customer-validator-client'

const canonicalUuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

export type RegisteredCustomerValidationActionResult = {
  status: RegisteredCustomerFileValidationStatus | 'unavailable'
}

export async function requestRegisteredCustomerFileValidation(
  submissionId: unknown,
  fileId: unknown,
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

  const { supabase } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc(
    'get_registered_customer_upload_context',
    { p_submission_id: normalizedSubmissionId },
  )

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

  const validatorResult =
    await validateRegisteredCustomerFile(canonicalFileId)

  if (!validatorResult.available) {
    return { status: 'unavailable' }
  }

  // CR-10: a trusted validator response already names this authorized file.
  // Photo must never block its screen update on a redundant second context RPC.
  // The subsequent server render still determines whether the file is valid
  // and whether any quotation may be offered for payment.
  if (context.service_code === 'photo_print') {
    return { status: validatorResult.status }
  }

  const { data: refreshedData, error: refreshedError } =
    await supabase.rpc(
      'get_registered_customer_upload_context',
      { p_submission_id: normalizedSubmissionId },
    )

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

  return refreshedFile.validation_status === validatorResult.status
    ? { status: validatorResult.status }
    : { status: 'unavailable' }
}
