export const physicalFinishingCodes = ['folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'] as const
export type PhysicalFinishingCode = typeof physicalFinishingCodes[number]
export type FinishingAvailability = { code: PhysicalFinishingCode; is_active: boolean; quantity_available: number; status: 'available' | 'not_available' | 'out_of_stock' }
export function isPhysicalFinishing(code: unknown): code is PhysicalFinishingCode {
  return typeof code === 'string' && (physicalFinishingCodes as readonly string[]).includes(code)
}
export function finishingForPaper(code: unknown, paper: string | null | undefined) {
  if (!isPhysicalFinishing(code) || !paper) return undefined
  return code.replace(/_(short|long)$/, paper === 'long' ? '_long' : '_short') as PhysicalFinishingCode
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

export function finishingIssue(rows: FinishingAvailability[] | null | undefined, code: string | undefined, quantity: unknown) {
  if (!isPhysicalFinishing(code)) return null
  const item = rows?.find(row => row.code === code)
  if (!item?.is_active || item.status === 'not_available') return 'This size is unavailable. Choose another size or finishing.'
  if (item.status === 'out_of_stock' || item.quantity_available < 1) return 'This size is out of stock. Choose another size or finishing.'
  const count = Number(quantity)
  if (!Number.isSafeInteger(count) || count < 1) return 'Enter a whole finishing quantity of at least 1.'
  if (count > item.quantity_available) return `Only ${item.quantity_available} available in this size. Reduce the quantity or choose another size.`
  return null
}

export function finishingSaveError(message?: string) {
  if (message?.includes('Finishing is OUT OF STOCK')) return 'Insufficient finishing stock. Reduce the quantity or choose another size or finishing.'
  if (message?.includes('Finishing is NOT AVAILABLE')) return 'This finishing is unavailable. Choose another option.'
  return null
}
