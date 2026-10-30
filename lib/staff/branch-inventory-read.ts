import type { BranchInventoryItem } from '../../app/staff/inventory/inventory-restock-card'
import { parseBottleAccounting, parsePackageAccounting, parseThresholdIntent } from '../inventory/unit-presentation'
import { parsePhotoPaperAccounting } from '../inventory/photo-paper'
import { parsePhysicalPackageDetails } from '../inventory/stock-presentation'

const record = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null
const number = (value: unknown) => {
  const parsed = typeof value === 'number' ? value : Number(value)
  return Number.isFinite(parsed) ? parsed : null
}

export function parseBranchInventory(value: unknown): BranchInventoryItem[] {
  if (!Array.isArray(value)) return []
  return value.flatMap((entry) => {
    if (!record(entry)) return []
    const quantityOnHand = number(entry.quantity_on_hand)
    const minimumThreshold = number(entry.minimum_threshold)
    const unitsPerReportingUnit = number(entry.units_per_reporting_unit)
    if (typeof entry.inventory_item_id !== 'string' || typeof entry.code !== 'string'
      || typeof entry.display_name !== 'string' || typeof entry.category !== 'string'
      || typeof entry.base_unit !== 'string'
      || (entry.reporting_unit !== null && typeof entry.reporting_unit !== 'string')
      || quantityOnHand === null || minimumThreshold === null || unitsPerReportingUnit === null) return []
    return [{
      inventoryItemId: entry.inventory_item_id, code: entry.code, displayName: entry.display_name,
      category: entry.category, baseUnit: entry.base_unit, reportingUnit: entry.reporting_unit,
      unitsPerReportingUnit, quantityOnHand, minimumThreshold,
      logicalPackages: parsePackageAccounting(entry.logical_packages, entry.code, quantityOnHand),
      logicalPhotoPaper: parsePhotoPaperAccounting(entry.logical_photo_paper, entry.code, quantityOnHand),
      physicalPackageDetails: parsePhysicalPackageDetails(entry.physical_package_details),
      logicalBottles: parseBottleAccounting(entry.logical_bottles, quantityOnHand), thresholdIntent: parseThresholdIntent(entry.threshold_intent),
    }]
  })
}
