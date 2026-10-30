// Photo evidence is an explicit physical count, never the floor/remainder of stock.
export const isPhotoPaper = (code: string) => code === 'a4_glossy_photo_paper' || code === 'a4_matte_photo_paper'
export type PhotoGroup = { unit: 'pack' | 'sheet'; capacity: number; count: number; remaining: number; unopened: boolean; whole: number; partial_count: number }
export type PhotoPaperAccounting = { contract_version: 1; status: 'verified' | 'unresolved'; version: number; whole_sheets: number | null; partial_sheets: number | null; groups: PhotoGroup[] | null; verified_at: string | null }
const object = (v: unknown): v is Record<string, unknown> => !!v && typeof v === 'object' && !Array.isArray(v)
const count = (v: unknown): v is number => Number.isSafeInteger(v) && Number(v) >= 0 && Number(v) <= 9999999999
export function photoQuantity(value: unknown): bigint {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0 || value > 9999999999.9999 || !/^\d{1,10}(?:\.\d{1,4})?$/.test(String(value))) throw new Error('Invalid photo-paper quantity.')
  const [whole, fraction = ''] = String(value).split('.')
  return BigInt(whole) * BigInt(10000) + BigInt(fraction.padEnd(4, '0'))
}
export function photoPhysicalCount(value: unknown, balance: number, maxGroups = 100) {
  if (!Array.isArray(value) || value.length > maxGroups) throw new Error('Invalid photo-paper groups.')
  let whole = 0, partial = 0, total = BigInt(0)
  for (const row of value) {
    if (!object(row) || Object.keys(row).sort().join(',') !== 'capacity,count,partial_count,remaining,unit,unopened,whole' ||
        !['pack', 'sheet'].includes(String(row.unit)) || typeof row.unopened !== 'boolean' ||
        !count(row.capacity) || row.capacity < 1 || !count(row.count) || row.count < 1 || !count(row.whole) || !count(row.partial_count)) throw new Error('Invalid physical photo-paper group.')
    const remaining = photoQuantity(row.remaining), intact = BigInt(row.whole) * BigInt(10000)
    if (row.unit === 'sheet' && row.capacity !== 1 || remaining <= BigInt(0)) throw new Error('Invalid sheet evidence.')
    if (row.unopened) {
      if (remaining !== BigInt(row.capacity) * BigInt(10000) || row.whole !== row.capacity || row.partial_count !== 0) throw new Error('Invalid full photo-paper group.')
      whole += row.whole * row.count
      total += remaining * BigInt(row.count)
    } else {
      const partialContents = remaining - intact
      if (row.unit === 'pack' && (row.count !== 1 || row.whole + row.partial_count > row.capacity) ||
          row.unit === 'sheet' && (row.whole !== 0 || row.count !== row.partial_count) ||
          partialContents < BigInt(0) || (row.partial_count === 0 ? partialContents !== BigInt(0) : partialContents <= BigInt(0) || partialContents >= BigInt(row.partial_count) * BigInt(10000))) throw new Error('Invalid counted partial sheets.')
      whole += row.whole; partial += row.partial_count; total += remaining
    }
    if (!Number.isSafeInteger(whole) || !Number.isSafeInteger(partial)) throw new Error('Physical count limit exceeded.')
  }
  if (total !== photoQuantity(balance)) throw new Error('Physical contents must match unchanged recorded stock.')
  return { whole, partial, groups: value as PhotoGroup[] }
}
export function parsePhotoPaperAccounting(value: unknown, code: string, balance: number): PhotoPaperAccounting | undefined {
  if (value === undefined || value === null && !isPhotoPaper(code)) return undefined
  if (!isPhotoPaper(code) || !object(value) || value.contract_version !== 1 || !Number.isSafeInteger(value.version) || Number(value.version) < 0 || !['verified', 'unresolved'].includes(String(value.status))) throw new Error('Invalid photo-paper accounting.')
  if (value.status === 'unresolved') {
    if (balance === 0 || value.whole_sheets !== null || value.partial_sheets !== null || value.groups !== null || value.verified_at !== null) throw new Error('Invalid unverified photo-paper evidence.')
  } else {
    const physical = photoPhysicalCount(value.groups, balance, 200)
    if (value.whole_sheets !== physical.whole || value.partial_sheets !== physical.partial ||
        (balance !== 0 && (typeof value.verified_at !== 'string' || !Number.isFinite(Date.parse(value.verified_at)))) ||
        (balance === 0 && value.verified_at !== null && (typeof value.verified_at !== 'string' || !Number.isFinite(Date.parse(value.verified_at))))) throw new Error('Photo-paper evidence differs from stock.')
  }
  return value as PhotoPaperAccounting
}
