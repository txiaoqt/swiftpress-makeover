import type { InventoryBalance } from '../super-admin/inventory-administration'

export type PackageAdjustmentSuggestion = {
  kind: 'unopened' | 'opened'
  count: string
  capacity: string
  remaining: string
}

/** Draft only: uses existing VERIFIED package evidence. This is not a physical count. */
export function suggestPackagesAfterDecrease(
  item: InventoryBalance, quantity: string, selectedUnit: string,
): PackageAdjustmentSuggestion[] | null {
  if (item.logical_packages?.status !== 'verified' ||
    item.logical_packages.contract_version !== 1 ||
    !item.physical_package_details ||
    item.physical_package_details.version !== item.logical_packages.version ||
    !/^\d{1,10}$/.test(quantity) || BigInt(quantity) === BigInt(0) ||
    (selectedUnit !== item.base_unit && selectedUnit !== item.reporting_unit)) return null

  const scale = (value: string | number): bigint | null => {
    const raw = String(value)
    if (!/^\d+(?:\.\d{1,4})?$/.test(raw)) return null
    const [whole, fraction = ''] = raw.split('.')
    return BigInt(whole) * BigInt(10000) + BigInt((fraction + '0000').slice(0, 4))
  }
  const base = scale(item.quantity_on_hand)
  const factor = selectedUnit === item.base_unit ? BigInt(10000) : scale(item.units_per_reporting_unit)
  if (base === null || factor === null || factor <= BigInt(0)) return null
  let toRemove = BigInt(quantity) * factor
  if (toRemove <= BigInt(0) || toRemove > base) return null
  const all: Array<{ capacity: bigint; unopened: bigint; opened: bigint }> = []
  let total = BigInt(0)
  for (const row of item.physical_package_details.capacities) {
    if (row.unit !== item.reporting_unit || row.opened_count > 1 ||
      !Number.isSafeInteger(row.unopened) || row.unopened < 0 || ![0, 1].includes(row.opened_count)) return null
    const capacity = row.capacity === null ? null : scale(row.capacity)
    const opened = scale(row.opened_base)
    if (opened === null || (row.opened_count === 1 && opened <= BigInt(0)) ||
      (row.unopened > 0 && (capacity === null || capacity <= BigInt(0))) ||
      (capacity !== null && opened > capacity)) return null
    all.push({ capacity: capacity ?? BigInt(0), unopened: BigInt(row.unopened), opened })
    total += BigInt(row.unopened) * (capacity ?? BigInt(0)) + opened
  }
  if (total !== base) return null
  const output: PackageAdjustmentSuggestion[] = []
  const value = (amount: bigint) => {
    const whole = (amount / BigInt(10000)).toString()
    const rem = (amount % BigInt(10000)).toString().padStart(4, '0').replace(/0+$/, '')
    return rem ? whole + '.' + rem : whole
  }

  // Tracked opened packages first. The operator must confirm actual packages match.
  for (const group of all) {
    if (group.opened <= BigInt(0)) continue
    const taken = toRemove < group.opened ? toRemove : group.opened
    const remaining = group.opened - taken
    toRemove -= taken
    if (remaining > BigInt(0)) output.push({ kind: 'opened', capacity: group.capacity ? value(group.capacity) : '', count: '', remaining: value(remaining) })
  }

  for (const group of all) {
    if (group.unopened === BigInt(0)) continue
    if (group.capacity <= BigInt(0)) return null
    const removedFull = toRemove / group.capacity < group.unopened ? toRemove / group.capacity : group.unopened
    let unopened = group.unopened - removedFull
    toRemove -= removedFull * group.capacity
    if (toRemove > BigInt(0) && unopened > BigInt(0)) {
      unopened -= BigInt(1)
      const partial = group.capacity - toRemove
      toRemove = BigInt(0)
      if (partial > BigInt(0)) output.push({ kind: 'opened', count: '', capacity: value(group.capacity), remaining: value(partial) })
    }
    if (unopened > BigInt(0)) output.push({ kind: 'unopened', count: unopened.toString(), capacity: value(group.capacity), remaining: '' })
  }

  if (toRemove !== BigInt(0) || output.length > 100) return null
  return output
}
