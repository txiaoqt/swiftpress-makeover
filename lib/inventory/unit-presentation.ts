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
export type BottleAccounting = { status: 'verified' | 'unresolved'; version: number; unopened: number | null; contract_version?: 1; unopened_base?: string | null; opened_base?: string | null; opened_count?: number | null; package_units?: PackageUnitEvidence[] | null }
export type ThresholdIntent = { basis: 'base' | 'package' | 'legacy'; quantity?: number; selected_unit?: string; current_base?: number } | null

export function parseBottleAccounting(value: unknown, balance?: number): BottleAccounting | undefined {
  if (value === undefined) return undefined
  if (!value || typeof value !== 'object') throw new Error('Invalid bottle accounting.')
  const v = value as Record<string, unknown>
  if (!['verified', 'unresolved'].includes(String(v.status)) || !Number.isSafeInteger(v.version) || Number(v.version) < 0 ||
      (v.status === 'verified' ? !Number.isSafeInteger(v.unopened) || Number(v.unopened) < 0 : v.unopened !== null)) {
    throw new Error('Invalid bottle accounting.')
  }
  if (v.contract_version === undefined && ['unopened_base', 'opened_base', 'opened_count', 'package_units'].some(key => key in v)) throw new Error('Incomplete bottle accounting contract.')
  if (v.contract_version !== undefined) {
    const parsed = parsePackageEvidence(v, balance)
    if (parsed.package_units?.some(group => group.unit !== 'bottle')) throw new Error('Invalid bottle package unit.')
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

const packagedItemCodes = new Set([
  'short_bond_paper', 'long_bond_paper', 'a4_bond_paper',
  'a4_c2s_glossy_120_paper', 'a4_c2s_glossy_150_paper', 'a4_c2s_matte_150_paper',
  'a5_c2s_glossy_120_paper', 'a5_c2s_glossy_150_paper', 'a5_c2s_matte_150_paper',
  'lamination_unit', 'tarpaulin_black_ink', 'tarpaulin_cyan_ink',
  'tarpaulin_magenta_ink', 'tarpaulin_yellow_ink', 'tarpaulin_eyelets',
])

function exactQuantity(value: bigint): string {
  const whole = (value / BigInt(10000)).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ',')
  const fraction = (value % BigInt(10000)).toString().padStart(4, '0').replace(/0+$/, '')
  return fraction ? `${whole}.${fraction}` : whole
}

// Compatibility presentation: the deployed read contract cannot yet prove opened
// contents. A calculated equivalent is never labeled as physical package evidence.
export function inventoryOnHandPresentation(item: PackageMetadata & {
  code: string; quantityOnHand: number; logicalBottles?: BottleAccounting; logicalPackages?: PackageAccounting | null
}): string | null {
  if (!packagedItemCodes.has(item.code) && !physicalInkCodes.has(item.code)) return null
  const balance = scaledQuantity(item.quantityOnHand)
  if (balance === null) throw new Error('Invalid inventory balance.')
  const baseLabel = (quantity: number) => item.baseUnit === 'milliliter' ? 'mL' : inventoryUnit(item.baseUnit, quantity)
  const base = `${exactQuantity(balance)} ${baseLabel(item.quantityOnHand)}`
  if (balance === BigInt(0)) return base
  const rawEvidence = packagedItemCodes.has(item.code) ? item.logicalPackages : item.logicalBottles?.contract_version === 1 ? item.logicalBottles : undefined
  if (rawEvidence) {
    const evidence = parsePackageEvidence(rawEvidence, item.quantityOnHand)
    if (evidence.status === 'verified' && evidence.package_units) {
      const full = evidence.package_units.filter(group => group.unopened > 0)
        .map(group => `${inventoryQuantity(group.unopened)} unopened ${inventoryUnit(group.unit, group.unopened)}`)
      const partial = evidence.package_units.filter(group => group.opened_count > 0).map(group => {
        const remaining = evidenceQuantity(group.opened_base)
        return `+ ${exactQuantity(remaining)} ${baseLabel(Number(remaining) / 10000)} ${group.opened_count === 1
          ? `in opened ${inventoryUnit(group.unit)}` : `across ${inventoryQuantity(group.opened_count)} opened ${inventoryUnit(group.unit, group.opened_count)}`}`
      })
      return [full.length ? full.join(' + ') : `0 unopened ${inventoryUnit(item.reportingUnit ?? 'pack', 0)}`, ...partial, `Total: ${base}`].join('\n')
    }
  }

  if (!rawEvidence && item.baseUnit === 'milliliter' && item.reportingUnit === 'bottle' && item.logicalBottles?.status === 'verified') {
    // Preserve known unopened counts, but never infer opened contents using the
    // latest capacity: historical batches may have different original capacities.
    const unopened = item.logicalBottles.unopened
    if (unopened === null || !Number.isSafeInteger(unopened) || unopened < 0) throw new Error('Invalid bottle accounting.')
    return `${inventoryQuantity(unopened)} unopened ${inventoryUnit('bottle', unopened)}\nOpened contents unavailable\n${base} recorded`
  }

  const lines = ['Unverified package count', `${base} recorded`]
  const capacity = scaledQuantity(item.unitsPerReportingUnit)
  if (item.reportingUnit && item.reportingUnit !== item.baseUnit && capacity !== null && capacity > BigInt(0)) {
    const packages = balance / capacity
    const remainder = balance % capacity
    const equivalent = [`${exactQuantity(packages * BigInt(10000))} ${inventoryUnit(item.reportingUnit, Number(packages))}`]
    if (remainder > BigInt(0)) equivalent.push(`${exactQuantity(remainder)} ${baseLabel(Number(remainder) / 10000)}`)
    lines.push(`Equivalent to ${equivalent.join(' + ')}; physical count not verified`)
  }
  return lines.join('\n')
}

export type PackageUnitEvidence = {
  unit: string; unopened: number; unopened_base: string; opened_count: number; opened_base: string
}
export type PackageAccounting = {
  contract_version: 1; status: 'verified' | 'unresolved'; version: number
  unopened: number | null; unopened_base: string | null; opened_count: number | null; opened_base: string | null
  package_units: PackageUnitEvidence[] | null
}

function evidenceQuantity(value: unknown): bigint {
  if (typeof value !== 'string' || !/^\d{1,10}\.\d{4}$/.test(value)) throw new Error('Invalid package quantity.')
  const [whole, fraction] = value.split('.')
  const scaled = BigInt(whole) * BigInt(10000) + BigInt(fraction)
  if (scaled > BigInt('99999999999999')) throw new Error('Invalid package quantity.')
  return scaled
}
const countEvidence = (value: unknown): value is number => Number.isSafeInteger(value) && Number(value) >= 0

function parsePackageEvidence(value: unknown, balance?: number): PackageAccounting {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Invalid package accounting.')
  const v = value as Record<string, unknown>
  if (v.contract_version !== 1 || !['verified', 'unresolved'].includes(String(v.status)) || !countEvidence(v.version)) {
    throw new Error('Unsupported package accounting.')
  }
  if (v.status === 'unresolved') {
    if (balance === 0 || [v.unopened, v.unopened_base, v.opened_count, v.opened_base, v.package_units].some(x => x !== null)) {
      throw new Error('Invalid unresolved package accounting.')
    }
    return v as PackageAccounting
  }
  if (!countEvidence(v.unopened) || !countEvidence(v.opened_count) || !Array.isArray(v.package_units) || v.package_units.length > 4) {
    throw new Error('Invalid verified package accounting.')
  }
  const unopenedBase = evidenceQuantity(v.unopened_base), openedBase = evidenceQuantity(v.opened_base)
  let unopened = 0, opened = 0, unopenedSum = BigInt(0), openedSum = BigInt(0)
  const units = new Set<string>()
  for (const entry of v.package_units) {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) throw new Error('Invalid package group.')
    const group = entry as Record<string, unknown>
    if (typeof group.unit !== 'string' || !['ream', 'bottle', 'pack', 'cartridge'].includes(group.unit) || units.has(group.unit) ||
        !countEvidence(group.unopened) || !countEvidence(group.opened_count)) throw new Error('Invalid package group.')
    const full = evidenceQuantity(group.unopened_base), partial = evidenceQuantity(group.opened_base)
    if ((group.unopened === 0) !== (full === BigInt(0)) || (group.opened_count === 0) !== (partial === BigInt(0)) ||
        group.unopened + group.opened_count === 0 || full < BigInt(group.unopened) || partial < BigInt(group.opened_count)) {
      throw new Error('Invalid package group totals.')
    }
    units.add(group.unit); unopened += group.unopened; opened += group.opened_count; unopenedSum += full; openedSum += partial
  }
  if (!Number.isSafeInteger(unopened) || !Number.isSafeInteger(opened) || unopened !== v.unopened || opened !== v.opened_count ||
      unopenedSum !== unopenedBase || openedSum !== openedBase ||
      (balance !== undefined && scaledQuantity(balance) !== unopenedBase + openedBase)) throw new Error('Package contents differ from Base stock.')
  return v as PackageAccounting
}

export function parsePackageAccounting(value: unknown, code: string, balance: number): PackageAccounting | undefined {
  if (value === undefined || value === null && !packagedItemCodes.has(code)) return undefined
  if (!packagedItemCodes.has(code)) throw new Error('Unexpected package accounting identity.')
  const parsed = parsePackageEvidence(value, balance)
  const allowed = code.startsWith('tarpaulin_') ? code === 'tarpaulin_eyelets' ? ['pack'] : ['bottle', 'pack', 'cartridge'] : ['ream']
  if (parsed.package_units?.some(group => !allowed.includes(group.unit))) throw new Error('Invalid inventory package unit.')
  return parsed
}
