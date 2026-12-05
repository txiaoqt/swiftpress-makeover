import { classifyRpcFailure, reportRpcFailure } from './rpc-failure'

// Explicit read allowlist: financial and state-transition RPCs cannot opt in.
type RecoverableRead = 'get_manual_service_configuration' | 'get_manual_document_pages' |
  'get_registered_customer_file_analysis_results' | 'get_registered_customer_upload_context' |
  'get_guest_upload_context' | 'public_shop_branding'

/** Two total attempts for safe reads; callers still strictly parse present data. */
export async function readWithRecovery<T extends { error: unknown; status?: number }>(
  operation: RecoverableRead,
  read: () => PromiseLike<T>,
): Promise<T> {
  for (let attempt = 0; ; attempt++) {
    try {
      const result = await read()
      if (!result.error || attempt === 1 || !retryable(result.error, result.status)) return result
      reportRpcFailure(operation, result.error, result.status)
    } catch (error) {
      if (attempt === 1 || !retryable(error)) throw error
      reportRpcFailure(operation, error)
    }
    await new Promise(resolve => setTimeout(resolve, 100 + Math.floor(Math.random() * 151)))
  }
}

function retryable(error: unknown, status?: number) {
  return ['statement_timeout', 'serialization_failure', 'deadlock', 'lock_contention',
    'temporary_unavailability', 'uncertain_transport'].includes(classifyRpcFailure(error, status))
}
