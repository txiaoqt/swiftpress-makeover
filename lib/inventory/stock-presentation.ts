import { inventoryQuantity, inventoryUnit, parseBottleAccounting, parsePackageAccounting, type BottleAccounting, type PackageAccounting } from './unit-presentation'
import { isPhotoPaper, parsePhotoPaperAccounting, photoQuantity, type PhotoPaperAccounting } from './photo-paper'

export type PhysicalPackageDetails = { contract_version: 1; version: number; verified_at: string | null; capacities: Array<{ unit: string; capacity: string | null; unopened: number; opened_count: number; opened_base: string }> }
export type InventoryStockItem = { code: string; baseUnit: string; reportingUnit: string | null; quantityOnHand: number; logicalBottles?: BottleAccounting; logicalPackages?: PackageAccounting | null; logicalPhotoPaper?: PhotoPaperAccounting; physicalPackageDetails?: PhysicalPackageDetails }
const packaged = new Set(['short_bond_paper', 'long_bond_paper', 'a4_bond_paper', 'a4_c2s_glossy_120_paper', 'a4_c2s_glossy_150_paper', 'a4_c2s_matte_150_paper', 'a5_c2s_glossy_120_paper', 'a5_c2s_glossy_150_paper', 'a5_c2s_matte_150_paper', 'lamination_unit', 'tarpaulin_black_ink', 'tarpaulin_cyan_ink', 'tarpaulin_magenta_ink', 'tarpaulin_yellow_ink', 'tarpaulin_eyelets'])
const inks = new Set(['black_ink', 'cyan_ink', 'magenta_ink', 'yellow_ink', 'tarpaulin_black_ink', 'tarpaulin_cyan_ink', 'tarpaulin_magenta_ink', 'tarpaulin_yellow_ink'])
const quantity = (v: unknown): v is string => typeof v === 'string' && /^\d{1,10}\.\d{4}$/.test(v)
const count = (v: unknown): v is number => Number.isSafeInteger(v) && Number(v) >= 0
export function parsePhysicalPackageDetails(value: unknown): PhysicalPackageDetails | undefined {
  if (value === undefined || value === null) return undefined
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Invalid physical capacity evidence.')
  const v = value as PhysicalPackageDetails
  if (v.contract_version !== 1 || !count(v.version) || !Array.isArray(v.capacities) || v.capacities.length > 100 ||
      v.verified_at !== null && (typeof v.verified_at !== 'string' || !Number.isFinite(Date.parse(v.verified_at)))) throw new Error('Invalid physical capacity contract.')
  for (const row of v.capacities) if (!row || !['bottle', 'ream', 'pack', 'cartridge'].includes(row.unit) ||
      row.capacity !== null && (!quantity(row.capacity) || Number(row.capacity) <= 0) || !count(row.unopened) || !count(row.opened_count) || !quantity(row.opened_base) || row.capacity === null && row.unopened > 0) throw new Error('Invalid original package capacity.')
  return v
}
export function inventoryStockPresentation(item: InventoryStockItem) {
  const { code, quantityOnHand: balance } = item
  if (!Number.isFinite(balance) || balance < 0 || balance > 9999999999.9999 || !/^\d+(?:\.\d{1,4})?$/.test(String(balance))) throw new Error('Invalid stock balance.')
  const photo = isPhotoPaper(code), unit = item.baseUnit === 'milliliter' ? 'mL' : inventoryUnit(item.baseUnit, balance)
  const stock = { value: inventoryQuantity(balance), label: photo && balance > 0 ? 'Recorded paper (A4 sheets)' : unit, unverified: false, secondary: [] as string[], details: [] as Array<{ label: string; value: string }> }
  const proof = packaged.has(code) ? parsePackageAccounting(item.logicalPackages, code, balance) : inks.has(code) ? parseBottleAccounting(item.logicalBottles, balance) : undefined
  const physical = parsePhotoPaperAccounting(item.logicalPhotoPaper, code, balance)
  if (balance === 0) return stock
  if (!photo && !packaged.has(code) && !inks.has(code)) return stock
  if (photo) {
    if (physical?.status !== 'verified' || !physical.groups) { stock.unverified = true; return stock }
    stock.value = inventoryQuantity(physical.whole_sheets!); stock.label = `Whole ${inventoryUnit('sheet', physical.whole_sheets!)}`
    if (physical.partial_sheets) stock.secondary.push(`${inventoryQuantity(physical.partial_sheets)} partial ${inventoryUnit('sheet', physical.partial_sheets)} in use`)
    for (const [index, group] of physical.groups.entries()) {
      if (group.unit === 'pack') stock.details.push({ label: `${group.unopened ? 'Full pack' : 'Pack in use'} ${index + 1}`, value: group.unopened ? `${inventoryQuantity(group.count)} ${inventoryUnit('pack', group.count)} × ${inventoryQuantity(group.capacity)} sheets (original capacity)` : `Original capacity: ${inventoryQuantity(group.capacity)} sheets; ${inventoryQuantity(group.whole)} whole sheets; ${inventoryQuantity(group.partial_count)} partial sheets in use` })
    }
    if (physical.partial_sheets) {
      const partial = physical.groups.reduce((sum, group) => sum + (group.unopened ? BigInt(0) : photoQuantity(group.remaining) - BigInt(group.whole) * BigInt(10000)), BigInt(0))
      const area = (partial * BigInt(6237) + BigInt(50000)) / BigInt(100000)
      stock.details.push({ label: 'Estimated remaining paper area', value: `≈ ${inventoryQuantity(Number(area))} cm²` })
    }
    stock.details.push({ label: 'Physical sheets', value: `${inventoryQuantity(physical.whole_sheets!)} whole sheets${physical.partial_sheets ? `; ${inventoryQuantity(physical.partial_sheets)} partial sheets in use` : ''}` }, { label: 'Recorded paper balance', value: `${inventoryQuantity(balance)} A4 sheets` }, { label: 'Verification', value: `Initial physical count; partial sheets used first; tracking version ${physical.version}${physical.verified_at ? `; ${physical.verified_at}` : ''}` }, { label: 'Estimation notice', value: "Estimated from recorded paper consumption. Actual usable size depends on the remaining paper's shape." })
    return stock
  }
  if (proof?.status !== 'verified' || proof.unopened === null) { stock.unverified = true; return stock }
  const groups = proof.package_units
  const fullGroups = groups?.filter(group => group.unopened > 0) ?? []
  const fullUnit = fullGroups.length === 1 ? fullGroups[0].unit : fullGroups.length > 1 ? 'pack' : item.reportingUnit ?? 'pack'
  stock.value = inventoryQuantity(proof.unopened); stock.label = `Full ${inventoryUnit(fullUnit, proof.unopened)}`
  if (groups) {
    for (const group of groups) {
      if (group.opened_count) stock.secondary.push(`${inventoryQuantity(group.opened_count)} ${inventoryUnit(group.unit, group.opened_count)} in use`)
      if (group.unopened) stock.details.push({ label: `Contents of Full ${inventoryUnit(group.unit, group.unopened)}`, value: `${inventoryQuantity(Number(group.unopened_base))} ${unit}` })
      if (group.opened_count) stock.details.push({ label: `Contents of ${inventoryUnit(group.unit, group.opened_count)} in use`, value: `${inventoryQuantity(Number(group.opened_base))} ${unit} across ${inventoryQuantity(group.opened_count)} ${inventoryUnit(group.unit, group.opened_count)}` })
    }
  } else stock.secondary.push('In-use details unavailable')
  const capacities = parsePhysicalPackageDetails(item.physicalPackageDetails)
  if (capacities && capacities.version !== proof.version) throw new Error('Stale package capacity evidence.')
  if (capacities && groups) {
    for (const group of groups) {
      const rows = capacities.capacities.filter(row => row.unit === group.unit)
      if (rows.reduce((n, row) => n + row.unopened, 0) !== group.unopened || rows.reduce((n, row) => n + row.opened_count, 0) !== group.opened_count ||
          rows.reduce((n, row) => n + photoQuantity(Number(row.capacity ?? 0)) * BigInt(row.unopened), BigInt(0)) !== photoQuantity(Number(group.unopened_base)) ||
          rows.reduce((n, row) => n + photoQuantity(Number(row.opened_base)), BigInt(0)) !== photoQuantity(Number(group.opened_base))) throw new Error('Package capacities differ from verified contents.')
    }
    if (capacities.capacities.some(row => !groups.some(group => group.unit === row.unit))) throw new Error('Unrelated capacity evidence.')
  }
  for (const [index, row] of (capacities?.capacities ?? []).entries()) stock.details.push({ label: `Original ${inventoryUnit(row.unit)} capacity ${index + 1}`, value: row.capacity === null ? 'Original capacity unknown; remaining contents were explicitly counted.' : `${inventoryQuantity(Number(row.capacity))} ${unit}` })
  if (!capacities) stock.details.push({ label: 'Original capacities', value: 'Not supplied by this database contract; current configuration is not historical evidence.' })
  stock.details.push({ label: 'Recorded Base stock', value: `${inventoryQuantity(balance)} ${unit}` }, { label: 'Verification', value: `Verified package records; tracking version ${proof.version}${capacities?.verified_at ? `; ${capacities.verified_at}` : ''}` })
  if (inks.has(code)) stock.details.push({ label: 'Estimation notice', value: 'Ink consumption is estimated, not printer-sensor measurement. Package records do not measure remaining ink physically.' })
  return stock
}
