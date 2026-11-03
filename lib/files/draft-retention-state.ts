/** Application-first compatibility. Only an absent additive function permits
 * the existing read path; present malformed/denied contracts fail closed. */
export function canContinueRegisteredDraft(result: { data: unknown; error: { code?: string } | null }): boolean {
  if (result.error) return ['PGRST202', '42883'].includes(result.error.code ?? '')
  if (!result.data || typeof result.data !== 'object' || Array.isArray(result.data)) return false
  const r = result.data as Record<string, unknown>
  return Object.keys(r).sort().join(',') === 'can_continue,protocol' && r.protocol === 1 && r.can_continue === true
}
