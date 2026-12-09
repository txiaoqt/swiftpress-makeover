import { normalizeDocumentPreferences } from './document-preferences'
import { parseFinishingAvailability, type FinishingAvailability } from './finishing-semantics'
import type { UnifiedPreferences } from './unified-order-state'

export type PendingDocumentPreferences = {
  submission_id: string; branch_id: string; service_code: string
  preferences: UnifiedPreferences; revision: string
  finishing_availability: FinishingAvailability[] | null
}
export function preferenceSelection(service: string, input: UnifiedPreferences): UnifiedPreferences {
  return normalizeDocumentPreferences(service, { ...(service === 'book_binding'
    ? { titleLines: '0', names: '0' } : { finishingCode: 'none', finishingQuantity: '1' }),
    ...(service === 'colored_print' ? { paperStock: null } : {}), ...input })
}
export function preferenceSelectionKey(service: string, input: UnifiedPreferences) {
  const p = preferenceSelection(service, input)
  if (p.finishingCode === 'none' || p.finishingCode === 'staple') p.finishingQuantity = '1'
  return JSON.stringify(Object.entries(p).sort(([a], [b]) => a.localeCompare(b)))
}
export function validPreferenceSelection(service: string, input: UnifiedPreferences) {
  const p = preferenceSelection(service, input)
  return !!p.paperSize && !!p.copies && (service === 'book_binding'
    ? p.titleLines !== '' && p.names !== '' : !!p.finishingCode && p.finishingQuantity !== '')
}
export function parsePendingDocumentPreferences(value: unknown, id: string, service: string, branch?: string): PendingDocumentPreferences | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const r = value as Record<string, unknown>
  if (Object.keys(r).sort().join(',') !== 'branch_id,finishing_availability,preferences,revision,service_code,submission_id' ||
      r.submission_id !== id || r.service_code !== service || !['bw_print', 'colored_print', 'book_binding'].includes(service) ||
      typeof r.branch_id !== 'string' || !/^[0-9a-f-]{36}$/i.test(r.branch_id) || (branch && branch !== r.branch_id) ||
      typeof r.revision !== 'string' || !/^[0-9a-f]{32}$/.test(r.revision) || !r.preferences || typeof r.preferences !== 'object' || Array.isArray(r.preferences)) return null
  const preferences = preferenceSelection(service, r.preferences as UnifiedPreferences)
  if (JSON.stringify(Object.entries(preferences).sort()) !== JSON.stringify(Object.entries(r.preferences).sort())) return null
  const availability = service === 'book_binding' ? null : parseFinishingAvailability(r.finishing_availability)
  if (service === 'book_binding' ? r.finishing_availability !== null : !availability) return null
  return { submission_id: id, branch_id: r.branch_id, service_code: service, preferences, revision: r.revision, finishing_availability: availability }
}
type Client = { rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { code?: string } | null }> }
export async function readPendingDocumentPreferences(client: Client, rpc: string, args: Record<string, unknown>, id: string, service: string, branch: string) {
  const { data, error } = await client.rpc(rpc, args)
  if (error && ['PGRST202', '42883'].includes(error.code ?? '')) return null
  const parsed = !error && parsePendingDocumentPreferences(data, id, service, branch)
  if (!parsed) throw new Error('SwiftPress could not verify saved print preferences.')
  return parsed
}
