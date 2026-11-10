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
    !/^\d{1,10}$/.test(quantity) || BigInt(quantity) === 0n ||
    (selectedUnit !== item.base_unit && selectedUnit !== item.reporting_unit)) return null

  const scale = (value: string | number): bigint | null => {
    const raw = String(value)
    if (!/^\d+(?:\.\d{1,4})?$/.test(raw)) return null
    const [whole, fraction = ''] = raw.split('.')
    return BigInt(whole) * 10000n + BigInt((fraction + '0000').slice(0, 4))
  }
  const base = scale(item.quantity_on_hand)
  const factor = selectedUnit === item.base_unit ? 10000n : scale(item.units_per_reporting_unit)
  if (base === null || factor === null || factor <= 0n) return null
  let toRemove = BigInt(quantity) * factor
  if (toRemove <= 0n || toRemove > base) return null
  const all: Array<{ capacity: bigint; unopened: bigint; opened: bigint }> = []
  let total = 0n
  for (const row of item.physical_package_details.capacities) {
    if (row.unit !== item.reporting_unit || row.opened_count > 1 ||
      !Number.isSafeInteger(row.unopened) || row.unopened < 0 || ![0, 1].includes(row.opened_count)) return null
    const capacity = row.capacity === null ? null : scale(row.capacity)
    const opened = scale(row.opened_base)
    if (opened === null || (row.opened_count === 1 && opened <= 0n) ||
      (row.unopened > 0 && (capacity === null || capacity <= 0n)) ||
      (capacity !== null && opened > capacity)) return null
    all.push({ capacity: capacity ?? 0n, unopened: BigInt(row.unopened), opened })
    total += BigInt(row.unopened) * (capacity ?? 0n) + opened
  }
  if (total !== base) return null
  const output: PackageAdjustmentSuggestion[] = []
  const value = (amount: bigint) => {
    const whole = (amount / 10000n).toString()
    const rem = (amount % 10000n).toString().padStart(4, '0').replace(/0+$/, '')
    return rem ? whole + '.' + rem : whole
  }

  // Tracked opened packages first. The operator must confirm actual packages match.
  for (const group of all) {
    if (group.opened <= 0n) continue
    const taken = toRemove < group.opened ? toRemove : group.opened
    const remaining = group.opened - taken
    toRemove -= taken
    if (remaining > 0n) output.push({ kind: 'opened', capacity: group.capacity ? value(group.capacity) : '', count: '', remaining: value(remaining) })
  }

  for (const group of all) {
    if (group.unopened === 0n) continue
    if (group.capacity <= 0n) return null
    const removedFull = toRemove / group.capacity < group.unopened ? toRemove / group.capacity : group.unopened
    let unopened = group.unopened - removedFull
    toRemove -= removedFull * group.capacity
    if (toRemove > 0n && unopened > 0n) {
      unopened -= 1n
      const partial = group.capacity - toRemove
      toRemove = 0n
      if (partial > 0n) output.push({ kind: 'opened', count: '', capacity: value(group.capacity), remaining: value(partial) })
    }
    if (unopened > 0n) output.push({ kind: 'unopened', count: unopened.toString(), capacity: value(group.capacity), remaining: '' })
  }

  if (toRemove !== 0n || output.length > 100) return null
  return output
}
