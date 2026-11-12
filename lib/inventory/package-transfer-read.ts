export type PackageChoice = {
  batch_id: string; capacity: string; unopened: string; opened_base: string; unit: string
}
export type PackageChoices =
  | { state: 'unavailable' }
  | { state: 'ineligible' }
  | { state: 'available'; version: number; requested_base: string; batches: PackageChoice[] }

export type ReceiptGroup = {
  capacity: string; remaining: string; count: string; unopened: boolean; unit: string
}
export type PackageReceipt =
  | { state: 'unavailable' }
  | { state: 'none' }
  | { state: 'record'; id: string; status: string; expected_version: number;
      packages: ReceiptGroup[]; selected_base: string }

const obj = (x: unknown): x is Record<string, unknown> =>
  typeof x === 'object' && x !== null && !Array.isArray(x)
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const precise = /^(?:0|[1-9]\d{0,9})(?:\.\d{1,4})?$/
const whole = /^(?:0|[1-9]\d{0,9})$/
const decimalString = (x: unknown): string => {
  const s = typeof x === 'number' ? String(x) : x
  if (typeof s !== 'string' || !precise.test(s)) throw Error('Invalid physical package amount.')
  return s
}
const countString = (x: unknown): string => {
  const s = typeof x === 'number' ? String(x) : x
  if (typeof s !== 'string' || !whole.test(s)) throw Error('Invalid physical package count.')
  return s
}
const version = (x: unknown): number => {
  const v = typeof x === 'string' && /^\d{1,15}$/.test(x) ? Number(x) : x
  if (!Number.isSafeInteger(v) || (v as number) < 0) throw Error('Invalid package version.')
  return v as number
}
export function readPackageChoices(input: unknown): PackageChoices {
  if (!obj(input) || typeof input.eligible !== 'boolean') throw Error('Invalid transfer package availability.')
  if (!input.eligible) return { state: 'ineligible' }
  if (!Array.isArray(input.batches) || input.batches.length > 100) throw Error('Invalid physical batch choices.')
  const seen = new Set<string>()
  const batches: PackageChoice[] = input.batches.map(value => {
    if (!obj(value) || typeof value.batch_id !== 'string' || !/^[1-9]\d{0,17}$/.test(value.batch_id) ||
        seen.has(value.batch_id) || typeof value.unit !== 'string' || !/^[a-z][a-z_]{0,30}$/.test(value.unit)) {
      throw Error('Invalid physical batch identity.')
    }
    seen.add(value.batch_id)
    return { batch_id: value.batch_id, capacity: decimalString(value.capacity),
      unopened: countString(value.unopened), opened_base: decimalString(value.opened_base),
      unit: value.unit }
  })
  return { state: 'available', version: version(input.version),
    requested_base: decimalString(input.requested_base), batches }
}

export function readPackageReceipt(input: unknown): PackageReceipt {
  if (input === null) return { state: 'none' }
  if (!obj(input) || typeof input.id !== 'string' || !uuid.test(input.id) ||
      typeof input.status !== 'string' ||
      !['awaiting_receipt','verified','recorded_unverified','discrepancy_reported'].includes(input.status) ||
      !Array.isArray(input.packages) || input.packages.length > 100) throw Error('Invalid protected receipt.')
  const packages: ReceiptGroup[] = input.packages.map(value => {
    if (!obj(value) || typeof value.unopened !== 'boolean' ||
        typeof value.unit !== 'string' || !/^[a-z][a-z_]{0,30}$/.test(value.unit))
      throw Error('Invalid protected package group.')
    return { capacity: decimalString(value.capacity), remaining: decimalString(value.remaining),
      count: countString(value.count), unopened: value.unopened, unit: value.unit }
  })
  return { state:'record', id:input.id, status:input.status,
    expected_version:version(input.expected_version),
    packages, selected_base:decimalString(input.selected_base) }
}
