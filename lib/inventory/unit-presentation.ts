const names: Record<string, [string, string]> = {
  square_foot: ['square foot', 'square feet'], linear_foot: ['linear foot', 'linear feet'],
  piece: ['piece', 'pieces'], sheet: ['sheet', 'sheets'], meter: ['meter', 'meters'],
  milliliter: ['milliliter', 'milliliters'], pack: ['package', 'packages'],
}

export function inventoryUnit(unit: string, quantity = 1): string {
  const pair = names[unit] ?? [unit.replaceAll('_', ' '), `${unit.replaceAll('_', ' ')}s`]
  return pair[Math.abs(quantity) === 1 ? 0 : 1]
}

export function inventoryUnitLabel(unit: string): string {
  const text = inventoryUnit(unit)
  return text.charAt(0).toUpperCase() + text.slice(1)
}

export function restockUnits(base: string, reporting: string | null): string[] {
  return reporting && reporting !== base ? [base, reporting] : [base]
}

export function inventoryQuantity(value: number): string {
  return new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 }).format(value)
}

// Presentation only: retain exact four-decimal database quantities at boundaries.
function scaledQuantity(value: number): bigint | null {
  const match = /^(\d+)(?:\.(\d{1,4}))?$/.exec(String(value))
  return match ? BigInt(match[1]) * BigInt(10000) + BigInt((match[2] ?? '').padEnd(4, '0')) : null
}

type PackageMetadata = { baseUnit: string; reportingUnit: string | null; unitsPerReportingUnit: number }
export type BottleAccounting = { status: 'verified' | 'unresolved'; version: number; unopened: number | null }
export type ThresholdIntent = { basis: 'base' | 'package' | 'legacy'; quantity?: number; selected_unit?: string; current_base?: number } | null

export function parseBottleAccounting(value: unknown): BottleAccounting | undefined {
  if (value === undefined) return undefined
  if (!value || typeof value !== 'object') throw new Error('Invalid bottle accounting.')
  const v = value as Record<string, unknown>
  if (!['verified', 'unresolved'].includes(String(v.status)) || !Number.isSafeInteger(v.version) || Number(v.version) < 0 ||
      (v.status === 'verified' ? !Number.isSafeInteger(v.unopened) || Number(v.unopened) < 0 : v.unopened !== null)) {
    throw new Error('Invalid bottle accounting.')
  }
  return v as BottleAccounting
}

export function parseThresholdIntent(value: unknown): ThresholdIntent | undefined {
  if (value === undefined || value === null) return value
  if (typeof value !== 'object' || !('basis' in value) || !['base', 'package', 'legacy'].includes(String(value.basis))) {
    throw new Error('Invalid threshold intent.')
  }
  const v = value as Exclude<ThresholdIntent, null>
  if (v.basis !== 'legacy' && (!Number.isSafeInteger(v.quantity) || Number(v.quantity) < 0 ||
      typeof v.selected_unit !== 'string' || typeof v.current_base !== 'number' || !Number.isFinite(v.current_base))) {
    throw new Error('Invalid threshold intent.')
  }
  return v
}

export function inventoryThresholdPresentation(item: PackageMetadata & { minimumThreshold: number; thresholdIntent?: ThresholdIntent }): string {
  const base = `${inventoryQuantity(item.minimumThreshold)} ${item.baseUnit === 'milliliter' ? 'mL' : inventoryUnit(item.baseUnit, item.minimumThreshold)}`
  // Bottle threshold labels require durable selected-unit evidence, never divisibility.
  if (item.baseUnit === 'milliliter' && item.reportingUnit === 'bottle') {
    const intent = item.thresholdIntent
    if (!intent || intent.basis === 'legacy' || intent.current_base !== item.minimumThreshold) return `${base} (threshold intent unresolved)`
    if (intent.basis === 'base') return base
    if (intent.selected_unit !== 'bottle' || intent.quantity === undefined) return `${base} (threshold intent unresolved)`
    const threshold = scaledQuantity(item.minimumThreshold)
    const capacity = scaledQuantity(item.unitsPerReportingUnit)
    if (threshold === null || capacity === null || capacity * BigInt(intent.quantity) !== threshold) return `${base} (threshold intent unresolved)`
    return `${inventoryQuantity(intent.quantity)} ${inventoryUnit('bottle', intent.quantity)} (${base})`
  }
  const threshold = scaledQuantity(item.minimumThreshold)
  const capacity = scaledQuantity(item.unitsPerReportingUnit)
  // Non-whole historical package equivalents remain explicitly in base units.
  if (!item.reportingUnit || item.reportingUnit === item.baseUnit || threshold === null ||
      capacity === null || capacity <= BigInt(0) || threshold % capacity !== BigInt(0)) return base
  const packages = Number(threshold / capacity)
  return `${inventoryQuantity(packages)} ${inventoryUnit(item.reportingUnit, packages)} (${base})`
}

const physicalInkCodes = new Set(['black_ink', 'cyan_ink', 'magenta_ink', 'yellow_ink',
  'tarpaulin_black_ink', 'tarpaulin_cyan_ink', 'tarpaulin_magenta_ink', 'tarpaulin_yellow_ink'])

// Unrelated items keep their existing display; missing bottle capacity is explicit.
export function inkBottlePresentation(item: PackageMetadata & { code: string; quantityOnHand: number; logicalBottles?: BottleAccounting }): string | null {
  if (!physicalInkCodes.has(item.code) || item.baseUnit !== 'milliliter' || item.reportingUnit !== 'bottle') return null
  if (item.logicalBottles?.status !== 'verified' || item.logicalBottles.unopened === null) return `UNRESOLVED (${inventoryQuantity(item.quantityOnHand)} mL)`
  return `${inventoryQuantity(item.logicalBottles.unopened)} ${inventoryUnit('bottle', item.logicalBottles.unopened)}`
}
