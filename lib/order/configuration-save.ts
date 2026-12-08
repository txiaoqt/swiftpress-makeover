/** Presentation-only equality. Server validation and quotation remain authoritative. */
export function configurationNumber(value: unknown): unknown {
  if (typeof value === 'string' && value.trim() !== '' && /^(0|[1-9][0-9]*)$/.test(value)) return Number(value)
  return value
}
export function configurationSelectionKey(value: unknown): string {
  function stable(input: unknown): unknown {
    if (typeof input === 'number' && !Number.isFinite(input)) return { invalidNumber: String(input) }
    if (Array.isArray(input)) return input.map(stable)
    if (input && typeof input === 'object') return Object.fromEntries(Object.entries(input).sort(([a], [b]) => a.localeCompare(b)).map(([key, item]) => [key, stable(item)]))
    return input
  }
  return JSON.stringify(stable(value))
}
export function bookSelection(paperSize: unknown, copies: unknown, titleLines: unknown, names: unknown) {
  return { paperSize, copies: configurationNumber(copies), titleLines: configurationNumber(titleLines), names: configurationNumber(names) }
}
export function printSelection(paperSize: unknown, paperStock: unknown, copies: unknown, finishing: string, quantity: unknown, lamination: Record<string, number>) {
  return { paperSize, paperStock, copies: configurationNumber(copies), finishing,
    finishingQuantity: ['folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short'].includes(finishing) ? configurationNumber(quantity) : null,
    lamination: finishing === 'lamination' ? lamination : {} }
}
export type SavedSelection = { source: string; key: string | null }
