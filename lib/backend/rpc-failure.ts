/** Closed diagnostic vocabulary. Never log backend messages, arguments or IDs. */
export function classifyRpcFailure(error: unknown) {
  const value = error && typeof error === 'object' ? error as { code?: unknown; status?: unknown; name?: unknown } : {}
  const code = typeof value.code === 'string' ? value.code : ''
  if (code === '57014') return 'statement_timeout'
  if (code === '40001') return 'serialization_failure'
  if (code === '40P01') return 'deadlock'
  if (code === '55P03') return 'lock_contention'
  if (code === 'PGRST202' || code === '42883' || code === 'PGRST205') return 'missing_contract'
  if (['28000', '28P01', 'PGRST301', 'PGRST302'].includes(code)) return 'invalid_session'
  if (code === '42501') return 'authorization'
  if (code.startsWith('22')) return 'invalid_input'
  if (['PT409', '55000', 'P0002', '23505', '23514'].includes(code)) return 'business_state'
  if (code.startsWith('08') || value.name === 'TypeError' || value.name === 'AbortError' || value.name === 'TimeoutError') return 'uncertain_transport'
  if (['PGRST000', 'PGRST001', 'PGRST002', 'PGRST003'].includes(code) ||
      [502, 503, 504].includes(Number(value.status))) return 'temporary_unavailability'
  return 'unknown_failure'
}

export function reportRpcFailure(operation: string, error: unknown) {
  console.error('SwiftPress protected read failed', { operation, category: classifyRpcFailure(error) })
}
