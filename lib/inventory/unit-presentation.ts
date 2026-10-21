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

export function inventoryThresholdPresentation(item: PackageMetadata & { minimumThreshold: number }): string {
  const base = `${inventoryQuantity(item.minimumThreshold)} ${item.baseUnit === 'milliliter' ? 'mL' : inventoryUnit(item.baseUnit, item.minimumThreshold)}`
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
export function inkBottlePresentation(item: PackageMetadata & { code: string; quantityOnHand: number }): string | null {
  if (!physicalInkCodes.has(item.code) || item.baseUnit !== 'milliliter' || item.reportingUnit !== 'bottle') return null
  const quantity = scaledQuantity(item.quantityOnHand)
  const capacity = scaledQuantity(item.unitsPerReportingUnit)
  if (quantity === null) return null
  if (capacity === null || capacity <= BigInt(0)) return `${inventoryQuantity(item.quantityOnHand)} mL (bottle capacity unavailable)`
  const bottles = quantity / capacity
  if (bottles > BigInt(0)) return `${inventoryQuantity(Number(bottles))} ${inventoryUnit('bottle', Number(bottles))}`
  const remaining = new Intl.NumberFormat('en-PH', {
    minimumFractionDigits: item.quantityOnHand % 1 === 0 ? 0 : 2, maximumFractionDigits: 4,
  }).format(item.quantityOnHand)
  return `0 bottle (${remaining} mL)`
}
