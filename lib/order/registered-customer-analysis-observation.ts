import type { RegisteredCustomerAnalysisResult } from './registered-customer-analysis-results'

export type RegisteredCustomerAnalysisObservationState =
  | 'idle'
  | 'queued'
  | 'processing'
  | 'completed'
  | 'failed'

export function registeredCustomerAnalysisObservationState(
  results: RegisteredCustomerAnalysisResult,
): RegisteredCustomerAnalysisObservationState {
  if (
    results.files.some(
      (file) => file.analysis?.status === 'failed',
    )
  ) {
    return 'failed'
  }

  if (
    results.files.length > 0 &&
    results.files.every(
      (file) => file.analysis?.status === 'completed',
    )
  ) {
    return 'completed'
  }

  if (
    results.files.some(
      (file) => file.analysis?.status === 'processing',
    )
  ) {
    return 'processing'
  }

  if (
    results.files.some(
      (file) => file.analysis?.status === 'queued',
    )
  ) {
    return 'queued'
  }

  return 'idle'
}
