/** Closed diagnostic vocabulary. Never log backend messages, arguments or IDs. */
export function classifyRpcFailure(error: unknown) {
  const value = error && typeof error === 'object' ? error as { code?: unknown; status?: unknown; name?: unknown } : {}
  const code = typeof value.code === 'string' ? value.code : ''
  if (code === '57014') return 'statement_timeout'
  if (code === 'PGRST202' || code === '42883' || code === 'PGRST205') return 'missing_contract'
  if (['42501', '28000', '28P01', 'PGRST301', 'PGRST302'].includes(code)) return 'authorization'
  if (['PT409', '55000', 'P0002', '23505', '23514', '22023'].includes(code)) return 'business_state'
  if (['PGRST000', 'PGRST001', 'PGRST002', 'PGRST003'].includes(code) ||
      [502, 503, 504].includes(Number(value.status)) || value.name === 'TypeError' || value.name === 'AbortError' || value.name === 'TimeoutError') return 'temporary_unavailability'
  return 'unknown_failure'
}

export function reportRpcFailure(operation: string, error: unknown) {
  console.error('SwiftPress protected read failed', { operation, category: classifyRpcFailure(error) })
}
