import { isPhysicalFinishing } from './finishing-semantics'
import type { UnifiedPreferences } from './unified-order-state'

export type DocumentPreferenceScope = { role: 'registered' | 'guest' | 'manual'; submissionId: string; service: string }
type PreferenceStorage = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>
const fallback = new Map<string, UnifiedPreferences>()

export function documentPreferenceKey(scope: DocumentPreferenceScope): string {
  return 'swiftpress:document-preferences:v1:' + scope.role + ':' + scope.submissionId + ':' + scope.service
}

/** Browser-only intent, never a quotation or an authorization decision. */
export function normalizeDocumentPreferences(service: string, input: unknown): UnifiedPreferences {
  if (!['bw_print', 'colored_print', 'book_binding'].includes(service) || !input || typeof input !== 'object' || Array.isArray(input)) return {}
  const raw = input as Record<string, unknown>
  const result: UnifiedPreferences = {}
  if (raw.paperSize === 'short' || raw.paperSize === 'a4' || raw.paperSize === 'long' || (service === 'colored_print' && raw.paperSize === 'a5')) result.paperSize = raw.paperSize
  if (service === 'colored_print' && (raw.paperStock === null || raw.paperStock === 'c2s_glossy_120' || raw.paperStock === 'c2s_glossy_150' || raw.paperStock === 'c2s_matte_150')) result.paperStock = raw.paperStock
  const numeric = (value: unknown, min: number, max: number) => typeof value === 'string'
    ? (/^[0-9]{1,10}$/.test(value) && Number(value) >= min && Number(value) <= max ? value : '') : undefined
  const copies = numeric(raw.copies, 1, 2147483647)
  if (copies !== undefined) result.copies = copies
  if (service !== 'book_binding') {
    if (raw.finishingCode === 'none' || raw.finishingCode === 'staple' || raw.finishingCode === 'folder' || isPhysicalFinishing(raw.finishingCode)) result.finishingCode = raw.finishingCode
    const finishingQuantity = numeric(raw.finishingQuantity, 1, 2147483647)
    if (finishingQuantity !== undefined) result.finishingQuantity = finishingQuantity
  }
  if (service === 'book_binding') {
    const titleLines = numeric(raw.titleLines, 0, 32767), names = numeric(raw.names, 0, 32767)
    if (titleLines !== undefined) result.titleLines = titleLines
    if (names !== undefined) result.names = names
  }
  if (result.paperStock !== undefined && result.paperSize &&
      (result.paperStock === null ? result.paperSize === 'a5' : result.paperSize !== 'a4' && result.paperSize !== 'a5')) result.paperSize = 'a4'
  return result
}

export function readDocumentPreferences(scope: DocumentPreferenceScope, storage: () => PreferenceStorage): UnifiedPreferences {
  const key = documentPreferenceKey(scope)
  if (fallback.has(key)) return normalizeDocumentPreferences(scope.service, fallback.get(key))
  try {
    const value = storage().getItem(key)
    return value && value.length <= 1024 ? normalizeDocumentPreferences(scope.service, JSON.parse(value)) : {}
  } catch { return {} }
}

export function writeDocumentPreferences(scope: DocumentPreferenceScope, input: UnifiedPreferences, storage: () => PreferenceStorage): UnifiedPreferences {
  const key = documentPreferenceKey(scope)
  const value = normalizeDocumentPreferences(scope.service, input)
  try {
    if (Object.keys(value).length) storage().setItem(key, JSON.stringify(value))
    else storage().removeItem(key)
    fallback.delete(key)
  } catch {
    fallback.set(key, value)
    if (fallback.size > 64) fallback.delete(fallback.keys().next().value!)
  }
  return value
}
