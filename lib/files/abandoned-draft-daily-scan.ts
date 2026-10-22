/** One daily catalog sweep, resumed in bounded pages by the existing coordinator.
 * Catalog observations and candidate queueing never authorize physical deletion.
 */
export type DailyScanState = 'disabled' | 'busy' | 'idle' | 'inventory' | 'history' | 'review'
export function parseDailyScan(value: unknown): { state: DailyScanState; observed: number; catalog_scope: 'restricted_owner_catalog' } | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const r = value as Record<string, unknown>
  if (r.protocol !== 1 || r.authorizes_deletion !== false
    || r.catalog_scope !== 'restricted_owner_catalog'
    || !['disabled', 'busy', 'idle', 'inventory', 'history', 'review'].includes(String(r.state))
    || typeof r.state !== 'string' || !Number.isSafeInteger(r.observed)
    || (r.observed as number) < 0 || (r.observed as number) > 100) return null
  return { state: r.state as DailyScanState, observed: r.observed as number, catalog_scope: 'restricted_owner_catalog' }
}
export async function observeDailyPages(
  page: () => Promise<unknown>, signal: AbortSignal,
): Promise<{ state: DailyScanState; observed: number; pages: number; catalog_scope: 'restricted_owner_catalog' }> {
  let observed = 0
  for (let pages = 1; pages <= 4; pages++) {
    signal.throwIfAborted()
    const result = parseDailyScan(await page())
    signal.throwIfAborted()
    if (!result) throw new Error('Daily catalog observation unavailable')
    observed += result.observed
    if (!['inventory', 'history'].includes(result.state) || pages === 4) return { ...result, observed, pages }
  }
  throw new Error('Daily page budget exhausted')
}
