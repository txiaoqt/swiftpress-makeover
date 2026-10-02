export const physicalFinishingCodes = ['folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'] as const
export type PhysicalFinishingCode = typeof physicalFinishingCodes[number]
export type FinishingAvailability = { code: PhysicalFinishingCode; is_active: boolean; quantity_available: number; status: 'available' | 'not_available' | 'out_of_stock' }
export function isPhysicalFinishing(code: unknown): code is PhysicalFinishingCode {
  return typeof code === 'string' && (physicalFinishingCodes as readonly string[]).includes(code)
}
export function parseFinishingAvailability(value: unknown): FinishingAvailability[] | null {
  if (!Array.isArray(value) || value.length !== physicalFinishingCodes.length) return null
  const codes = new Set<string>()
  for (const item of value) {
    if (!item || typeof item !== 'object' || !isPhysicalFinishing(item.code) || codes.has(item.code) || typeof item.is_active !== 'boolean' || typeof item.quantity_available !== 'number' || !Number.isFinite(item.quantity_available) || item.quantity_available < 0 || !['available','not_available','out_of_stock'].includes(item.status)) return null
    codes.add(item.code)
  }
  return value as FinishingAvailability[]
}
