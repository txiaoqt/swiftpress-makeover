// Photo evidence is an explicit physical count, never the floor/remainder of stock.
export const isPhotoPaper = (code: string) => code === 'a4_glossy_photo_paper' || code === 'a4_matte_photo_paper'
export type PhotoGroup = { unit: 'pack' | 'sheet'; capacity: number; count: number; remaining: number; unopened: boolean; whole: number; partial_count: number }
export type PhotoCountGroup = Omit<PhotoGroup, 'remaining'>
export type PhotoCountObservation = { request_id: string; version: number; groups: PhotoCountGroup[]; whole_sheets: number; partial_sheets: number; recorded_at: string; recorded_balance: number }
export type PhotoPaperAccounting = { contract_version: 1; status: 'verified' | 'unresolved'; version: number; whole_sheets: number | null; partial_sheets: number | null; groups: PhotoGroup[] | null; verified_at: string | null; count_contract_version?: 1; observation?: PhotoCountObservation | null }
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
// Counts describe observed pieces. No remaining area is inferred from the balance.
export function photoObservedCount(value: unknown) {
  if (!Array.isArray(value) || value.length > 100) throw new Error('Invalid observed photo-paper counts.')
  let whole = 0, partial = 0
  for (const row of value) {
    if (!object(row) || Object.keys(row).sort().join(',') !== 'capacity,count,partial_count,unit,unopened,whole' ||
        !['pack', 'sheet'].includes(String(row.unit)) || typeof row.unopened !== 'boolean' ||
        !count(row.capacity) || row.capacity < 1 || !count(row.count) || row.count < 1 || !count(row.whole) || !count(row.partial_count) ||
        row.unit === 'sheet' && row.capacity !== 1) throw new Error('Invalid observed sheet or pack count.')
    if (row.unopened) {
      if (row.whole !== row.capacity || row.partial_count !== 0) throw new Error('Invalid full sheet or pack count.')
      whole += row.whole * row.count
    } else {
      if (row.whole + row.partial_count === 0 || row.unit === 'pack' && (row.count !== 1 || row.whole + row.partial_count > row.capacity) ||
          row.unit === 'sheet' && (row.whole !== 0 || row.count !== row.partial_count)) throw new Error('Invalid partial-sheet count.')
      whole += row.whole; partial += row.partial_count
    }
    if (!Number.isSafeInteger(whole) || !Number.isSafeInteger(partial) || whole > 999999999999 || partial > 999999999999) throw new Error('Observed count limit exceeded.')
  }
  return { whole, partial, groups: value as PhotoCountGroup[] }
}

export function parsePhotoPaperAccounting(value: unknown, code: string, balance: number): PhotoPaperAccounting | undefined {
  if (value === undefined || value === null && !isPhotoPaper(code)) return undefined
  if (!isPhotoPaper(code) || !object(value) || value.contract_version !== 1 || !Number.isSafeInteger(value.version) || Number(value.version) < 0 || !['verified', 'unresolved'].includes(String(value.status))) throw new Error('Invalid photo-paper accounting.')
  if (value.count_contract_version !== undefined && value.count_contract_version !== 1) throw new Error('Invalid photo count capability.')
  if (value.observation !== undefined && value.observation !== null) {
    const observation = value.observation
    if (value.count_contract_version !== 1 || !object(observation) || typeof observation.request_id !== 'string' ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(observation.request_id) ||
        !Number.isSafeInteger(observation.version) || Number(observation.version) < 1 || Number(observation.version) > Number(value.version) ||
        typeof observation.recorded_at !== 'string' || !Number.isFinite(Date.parse(observation.recorded_at))) throw new Error('Invalid saved physical count.')
    const observed = photoObservedCount(observation.groups)
    photoQuantity(observation.recorded_balance)
    if (observed.whole !== observation.whole_sheets || observed.partial !== observation.partial_sheets ||
        observation.version === value.version && (observation.recorded_balance !== balance || value.status === 'verified' && (observed.partial > 0 || observed.whole !== balance))) throw new Error('Physical count is not exact verification.')
  }
  if (value.status === 'unresolved') {
    if (balance === 0 && !value.observation || value.whole_sheets !== null || value.partial_sheets !== null || value.groups !== null || value.verified_at !== null) throw new Error('Invalid unverified photo-paper evidence.')
  } else {
    const physical = photoPhysicalCount(value.groups, balance, 200)
    if (value.whole_sheets !== physical.whole || value.partial_sheets !== physical.partial ||
        (balance !== 0 && (typeof value.verified_at !== 'string' || !Number.isFinite(Date.parse(value.verified_at)))) ||
        (balance === 0 && value.verified_at !== null && (typeof value.verified_at !== 'string' || !Number.isFinite(Date.parse(value.verified_at))))) throw new Error('Photo-paper evidence differs from stock.')
  }
  return value as PhotoPaperAccounting
}
