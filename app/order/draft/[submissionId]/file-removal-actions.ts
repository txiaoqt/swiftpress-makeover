'use server'

import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { normalizeRegisteredCustomerSubmissionId } from '../../../../lib/order/registered-customer-submission'
import { removeCustomerDraftFile, type FileRemovalStatus } from '../../../../lib/order/customer-draft-file-removal'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

export async function removeRegisteredCustomerDraftFile(
  submissionId: unknown,
  fileId: unknown,
): Promise<{ status: FileRemovalStatus }> {
  const { customerId } = await requireRegisteredCustomer()
  const submission = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!submission || typeof fileId !== 'string' || !uuid.test(fileId)) {
    return { status: 'unavailable' }
  }
  return { status: await removeCustomerDraftFile(
    { kind: 'registered', customerId }, submission, fileId,
  ) }
}
