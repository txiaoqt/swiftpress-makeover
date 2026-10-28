const submissionUuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export function normalizeRegisteredCustomerSubmissionId(
  value: unknown,
) {
  if (typeof value !== 'string') {
    return null
  }

  if (value !== value.trim()) {
    return null
  }

  const normalizedValue =
    value.toLowerCase()

  return submissionUuidPattern.test(
    normalizedValue,
  )
    ? normalizedValue
    : null
}

function requireSubmissionId(
  submissionId: string,
) {
  const normalizedSubmissionId =
    normalizeRegisteredCustomerSubmissionId(
      submissionId,
    )

  if (!normalizedSubmissionId) {
    throw new Error(
      'Invalid Registered-Customer submission identifier.',
    )
  }

  return normalizedSubmissionId
}

export function registeredCustomerDraftPath(
  submissionId: string,
) {
  return `/order/draft/${requireSubmissionId(submissionId)}`
}

export function registeredCustomerAnalysisPath(
  submissionId: string,
) {
  return `${registeredCustomerDraftPath(submissionId)}/analysis`
}

export function registeredCustomerConfigurationPath(
  submissionId: string,
) {
  return `${registeredCustomerDraftPath(submissionId)}/configuration`
}

export function registeredCustomerReviewPath(
  submissionId: string,
) {
  return `${registeredCustomerDraftPath(submissionId)}/review`
}

export function registeredCustomerPaymentPath(
  submissionId: string,
) {
  return `${registeredCustomerDraftPath(submissionId)}/payment`
}

export function registeredCustomerDraftBranchSelectionPath(
  submissionId: string,
) {
  return `/branch-selection?submissionId=${requireSubmissionId(submissionId)}`
}

// Provider returns must remain reachable after the draft becomes converted.
export function registeredCustomerPaymentReturnPath(submissionId: string) {
  return `/order/payment-return/${requireSubmissionId(submissionId)}`
}
