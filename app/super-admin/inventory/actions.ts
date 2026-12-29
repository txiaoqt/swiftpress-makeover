'use server'

import { randomUUID } from 'node:crypto'

import { revalidatePath } from '@/web/invalidation'

import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { parseInventorySnapshot } from '../../../lib/super-admin/inventory-administration'

export type InventoryActionState = { status: 'idle' | 'error' | 'success'; message: string; idempotencyKey: string }
export type ThresholdActionState = { status: 'idle' | 'error' | 'success'; message: string }

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const maxScaled = BigInt("99999999999999")
const read = (form: FormData, key: string) => {
  const value = form.get(key)
  return typeof value === 'string' ? value.trim() : ''
}
function decimal(text: string): bigint | null {
  if (!/^(?:\d+(?:\.\d{1,4})?|\.\d{1,4})$/.test(text)) return null
  const [whole, fraction = ''] = text.split('.')
  const value = BigInt(whole || '0') * BigInt(10000) + BigInt(fraction.padEnd(4, '0') || '0')
  return value <= maxScaled ? value : null
}
function whole(text: string): bigint | null {
  return /^\d+$/.test(text) ? decimal(text) : null
}
function asText(value: bigint) {
  const whole = value / BigInt(10000)
  const fraction = (value % BigInt(10000)).toString().padStart(4, '0').replace(/0+$/, '')
  return fraction ? `${whole}.${fraction}` : `${whole}`
}
function fail(message: string, key: string): InventoryActionState {
  return { status: 'error', message, idempotencyKey: key }
}
function validResult(data: unknown, branchId: string, itemId: string): data is { already_applied: boolean; quantity_added?: number } {
  if (!data || typeof data !== 'object' || Array.isArray(data)) return false
  const result = data as Record<string, unknown>
  const balance = result.quantity_on_hand
  return result.branch_id === branchId && result.inventory_item_id === itemId &&
    typeof result.already_applied === 'boolean' && typeof balance === 'number' &&
    Number.isFinite(balance) && balance >= 0 && balance <= 9999999999.9999
}
function failureMessage(code: string | undefined, operation: 'restock' | 'adjustment' | 'threshold') {
  if (code === '42501') return 'Your Super Admin access is no longer active.'
  if (code === 'PT409') return 'Inventory configuration changed. Refresh the page and retry.'
  if (code === 'P0002') return 'The branch, item, or balance is no longer available. Refresh the page.'
  if (code === '22003') return 'The resulting balance would be outside the supported range.'
  if ((code === 'PT409' || code === '40001')) return 'The threshold changed. Refresh and retry.'
  if (code === '22023') return 'Check the entered quantity, identifier, and reason.'
  if (code === '23505') return 'This request identifier was used for another operation. Try again.'
  return `Unable to record the ${operation}. The outcome could not be confirmed; retry this request.`
}

export async function restockSuperAdminInventoryAction(state: InventoryActionState, form: FormData): Promise<InventoryActionState> {
  const { supabase } = await requireSuperAdmin()
  const branchId = read(form, 'branch_id')
  const itemId = read(form, 'inventory_item_id')
  const key = read(form, 'idempotency_key')
  const quantity = whole(read(form, 'quantity'))
  const reason = read(form, 'reason')
  if (!uuid.test(branchId) || !uuid.test(itemId) || !uuid.test(key) || key !== state.idempotencyKey) {
    return fail('Invalid request. Refresh the page and try again.', state.idempotencyKey)
  }
  if (quantity === null || quantity <= BigInt(0)) return fail('Enter a positive whole quantity.', key)
  if (reason.length > 200) return fail('The note must be 200 characters or fewer.', key)
  const inventoryResult = await supabase.rpc('get_super_admin_inventory', { p_branch_id: branchId })
  if (inventoryResult.error) return fail('Unable to verify the current inventory item. Refresh the page.', key)
  let item
  try {
    item = parseInventorySnapshot(inventoryResult.data, branchId).items.find(x => x.inventory_item_id === itemId)
  } catch {
    return fail('Unable to verify the current inventory item. Refresh the page.', key)
  }
  if (!item || !item.item_is_active) return fail('This active inventory item is no longer available.', key)
  const unit = item.reporting_unit ?? item.base_unit
  if (read(form, 'expected_restock_unit') !== unit || read(form, 'expected_base_unit') !== item.base_unit ||
    read(form, 'expected_conversion') !== String(item.units_per_reporting_unit)) {
    return fail('Inventory configuration changed. Refresh the page and retry.', key)
  }
  let baseQuantity = quantity
  if (unit !== item.base_unit) {
    const conversion = decimal(String(item.units_per_reporting_unit))
    if (conversion === null || conversion <= BigInt(0)) return fail('The configured conversion is unavailable.', key)
    const product = quantity * conversion
    if (product % BigInt(10000) !== BigInt(0)) return fail('The converted quantity needs more than four base-unit decimals.', key)
    baseQuantity = product / BigInt(10000)
  }
  if (baseQuantity <= BigInt(0) || baseQuantity > maxScaled) return fail('The converted quantity is outside the supported range.', key)
  const { data, error } = item.unit_contract_version === 1
    ? await supabase.rpc('restock_physical_inventory_unit', { p_branch_id: branchId, p_item_id: itemId, p_unit: unit, p_quantity: read(form, 'quantity'), p_request_id: key, p_reason: reason || null })
    : await supabase.rpc('restock_super_admin_branch_inventory', {
    p_branch_id: branchId, p_inventory_item_id: itemId, p_quantity: asText(baseQuantity),
    p_idempotency_key: key, p_reason: reason || null,
  })
  if (error) return fail(failureMessage(error.code, 'restock'), error.code === '23505' ? randomUUID() : key)
  if (!validResult(data, branchId, itemId) || (item.unit_contract_version === 1 && (typeof data.quantity_added !== 'number' || !Number.isFinite(data.quantity_added) || data.quantity_added <= 0 || data.quantity_added > 9999999999.9999))) {
    return fail('The result could not be confirmed. Retry this request.', key)
  }
  revalidatePath('/super-admin/inventory')
  return { status: 'success', idempotencyKey: randomUUID(), message: data.already_applied
    ? 'This restock was already recorded. The balance was not increased again.'
    : `Restock recorded: ${item.unit_contract_version === 1 ? String(data.quantity_added) : asText(baseQuantity)} ${item.base_unit.replaceAll('_', ' ')} added.` }
}

export async function adjustSuperAdminInventoryAction(state: InventoryActionState, form: FormData): Promise<InventoryActionState> {
  const { supabase } = await requireSuperAdmin()
  const branchId = read(form, 'branch_id')
  const itemId = read(form, 'inventory_item_id')
  const key = read(form, 'idempotency_key')
  const magnitude = whole(read(form, 'quantity'))
  const direction = read(form, 'direction')
  const reason = read(form, 'reason')
  if (!uuid.test(branchId) || !uuid.test(itemId) || !uuid.test(key) || key !== state.idempotencyKey) {
    return fail('Invalid request. Refresh the page and try again.', state.idempotencyKey)
  }
  if (magnitude === null || magnitude <= BigInt(0) || !['increase', 'decrease'].includes(direction)) {
    return fail('Choose a direction and positive whole quantity in the selected unit.', key)
  }
  if (!reason || reason.length > 200) return fail('Enter a reason of 200 characters or fewer.', key)
  const inventoryResult = await supabase.rpc('get_super_admin_inventory', { p_branch_id: branchId })
  if (inventoryResult.error) return fail('Unable to verify the current inventory item. Refresh the page.', key)
  let item
  try {
    item = parseInventorySnapshot(inventoryResult.data, branchId).items.find(x => x.inventory_item_id === itemId)
  } catch {
    return fail('Unable to verify the current inventory item. Refresh the page.', key)
  }
  if (!item || !item.item_is_active) return fail('This active inventory item is no longer available.', key)
  // Revision C02: never route a tracked physical-package adjustment through the
  // stock-only writer. Its ledger trigger intentionally makes packages Unverified.
  // The protected evidence-backed RPC below is the only supported adjustment
  // path for currently Verified physical packages; unresolved stock needs a
  // real package reconciliation before any new adjustment is permitted.
  if (item.logical_packages?.contract_version === 1 ||
      item.logical_photo_paper?.contract_version === 1) {
    return fail('Physical-package inventory requires exact verified package evidence. Use Verify Existing Packages first if Unverified; the ordinary adjustment cannot preserve package tracking.', key)
  }
  const selectedUnit = read(form, 'adjustment_unit')
  if (selectedUnit !== item.base_unit && (item.reporting_unit === null || selectedUnit !== item.reporting_unit)) {
    return fail('Choose an available adjustment unit.', key)
  }
  let baseMagnitude = magnitude
  if (selectedUnit !== item.base_unit) {
    const conversion = decimal(String(item.units_per_reporting_unit))
    if (conversion === null || conversion <= BigInt(0)) return fail('The configured conversion is unavailable.', key)
    const product = magnitude * conversion
    const decimalBaseAllowed = item.unit_contract_version === 1 && ['meter', 'milliliter'].includes(item.base_unit)
    if (product % BigInt(decimalBaseAllowed ? 10000 : 100000000) !== BigInt(0)) {
      return fail(decimalBaseAllowed
        ? 'The configured conversion must produce an exact base-unit adjustment within four decimal places. No rounding was applied.'
        : 'The configured conversion must produce a whole base-unit adjustment. No rounding was applied.', key)
    }
    baseMagnitude = product / BigInt(10000)
  }
  if (baseMagnitude <= BigInt(0) || baseMagnitude > maxScaled) return fail('The converted adjustment is outside the supported range.', key)
  const { data, error } = item.unit_contract_version === 1
    ? await supabase.rpc('adjust_physical_inventory_unit', { p_branch_id: branchId, p_item_id: itemId, p_unit: selectedUnit, p_quantity: read(form, 'quantity'), p_request_id: key, p_reason: reason, p_direction: direction })
    : await supabase.rpc('adjust_super_admin_branch_inventory', {
    p_branch_id: branchId, p_inventory_item_id: itemId,
    p_quantity_delta: `${direction === 'decrease' ? '-' : ''}${asText(baseMagnitude)}`,
    p_idempotency_key: key, p_reason: reason,
  })
  if (error) return fail(failureMessage(error.code, 'adjustment'), error.code === '23505' ? randomUUID() : key)
  if (!validResult(data, branchId, itemId)) {
    return fail('The result could not be confirmed. Retry this request.', key)
  }
  revalidatePath('/super-admin/inventory')
  return { status: 'success', idempotencyKey: randomUUID(), message: data.already_applied
    ? 'This adjustment was already recorded. The balance was not changed again.' : 'Manual adjustment recorded.' }
}

export async function updateSuperAdminInventoryThresholdAction(_state: ThresholdActionState, form: FormData): Promise<ThresholdActionState> {
  const { supabase } = await requireSuperAdmin()
  const branchId = read(form, 'branch_id')
  const itemId = read(form, 'inventory_item_id')
  const expected = decimal(read(form, 'expected_threshold'))
  const selectedQuantity = whole(read(form, 'target_threshold'))
  if (!uuid.test(branchId) || !uuid.test(itemId) || expected === null || selectedQuantity === null) {
    return { status: 'error', message: 'Enter a valid whole nonnegative threshold.' }
  }
  const inventoryResult = await supabase.rpc('get_super_admin_inventory', { p_branch_id: branchId })
  if (inventoryResult.error) return { status: 'error', message: 'Unable to verify the current inventory item. Refresh the page.' }
  let item
  try {
    item = parseInventorySnapshot(inventoryResult.data, branchId).items.find(x => x.inventory_item_id === itemId)
  } catch {
    return { status: 'error', message: 'Unable to verify the current inventory item. Refresh the page.' }
  }
  if (!item || !item.item_is_active) return { status: 'error', message: 'This active inventory item is no longer available.' }
  if (read(form, 'expected_base_unit') !== item.base_unit ||
    read(form, 'expected_reporting_unit') !== (item.reporting_unit ?? '') ||
    read(form, 'expected_conversion') !== String(item.units_per_reporting_unit)) {
    return { status: 'error', message: 'Inventory configuration changed. Refresh the page and retry.' }
  }
  const selectedUnit = read(form, 'threshold_unit')
  const requiredUnit = item.reporting_unit ?? item.base_unit
  if (selectedUnit !== requiredUnit) {
    return { status: 'error', message: 'Use the configured Reporting/Package threshold unit.' }
  }
  let target = selectedQuantity
  if (selectedUnit !== item.base_unit) {
    const conversion = decimal(String(item.units_per_reporting_unit))
    if (conversion === null || conversion <= BigInt(0)) {
      return { status: 'error', message: 'The configured conversion is unavailable.' }
    }
    const product = selectedQuantity * conversion
    if (product % BigInt(100000000) !== BigInt(0)) {
      return { status: 'error', message: 'The selected threshold must convert to a whole base-unit quantity. No rounding was applied.' }
    }
    target = product / BigInt(10000)
  }
  if (target > maxScaled) return { status: 'error', message: 'The converted threshold is outside the supported range.' }
  const { data, error } = await supabase.rpc('set_super_admin_inventory_threshold_unit', {
    p_branch_id: branchId, p_inventory_item_id: itemId,
    p_expected_minimum_threshold: asText(expected), p_quantity: read(form, 'target_threshold'),
    p_unit: selectedUnit, p_expected_base_unit: item.base_unit,
    p_expected_reporting_unit: item.reporting_unit,
    p_expected_conversion: String(item.units_per_reporting_unit),
  })
  if (error?.code === 'PGRST202' || error?.code === '42883') {
    return { status: 'error', message: 'Threshold updates are temporarily unavailable. Please try again after the inventory contract is installed.' }
  }
  if (error) return { status: 'error', message: failureMessage(error.code, 'threshold') }
  if (!data || typeof data !== 'object' || Array.isArray(data) || data.branch_id !== branchId ||
    data.inventory_item_id !== itemId || data.minimum_threshold !== Number(asText(target))) {
    return { status: 'error', message: 'The threshold result could not be confirmed. Refresh the page.' }
  }
  revalidatePath('/super-admin/inventory')
  return { status: 'success', message: 'Minimum threshold updated. Stock quantity was unchanged.' }
}

/**
 * Correction #2 â€” one protected transaction for a physical adjustment and an
 * explicitly counted replacement package breakdown. Without evidence the
 * ordinary adjustment action remains unchanged and conservative.
 */
export async function adjustWithVerifiedPackagesAction(state: InventoryActionState, form: FormData): Promise<InventoryActionState> {
  const { supabase } = await requireSuperAdmin()
  const branchId = read(form, 'branch_id')
  const itemId = read(form, 'inventory_item_id')
  const key = read(form, 'idempotency_key')
  const reconcileKey = read(form, 'package_reconciliation_id')
  const direction = read(form, 'direction')
  const unit = read(form, 'adjustment_unit')
  const quantity = read(form, 'quantity')
  const reason = read(form, 'reason')
  const expectedBalance = decimal(read(form, 'expected_balance'))
  const expectedVersionText = read(form, 'expected_version')
  const expectedVersion = Number(expectedVersionText)
  const evidence = read(form, 'package_evidence')
  const rawPackages = read(form, 'package_groups')
  if (!uuid.test(branchId) || !uuid.test(itemId) || !uuid.test(key) ||
    key !== state.idempotencyKey || !uuid.test(reconcileKey) || reconcileKey === key ||
    !['increase', 'decrease'].includes(direction) || whole(quantity) === null || Number(quantity) <= 0 ||
    !reason || reason.length > 200 ||
    !/^\d+$/.test(expectedVersionText) || !Number.isSafeInteger(expectedVersion) ||
    expectedVersion < 0 || expectedBalance === null ||
    evidence.length < 10 || evidence.length > 2000 || read(form, 'physically_verified') !== 'yes' ||
    rawPackages.length > 15000) {
    return fail('Enter the adjustment and confirm the exact physical package evidence.', key)
  }
  let packages: unknown
  try { packages = JSON.parse(rawPackages) } catch { return fail('Invalid physical package groups.', key) }
  if (!Array.isArray(packages) || packages.length > 100 ||
    packages.some(entry => !entry || typeof entry !== 'object' || Array.isArray(entry))) {
    return fail('Invalid physical package groups.', key)
  }
  const { data, error } = await supabase.rpc('adjust_inventory_with_package_evidence', {
    p_branch: branchId, p_item: itemId, p_unit: unit, p_quantity: quantity,
    p_request: key, p_reason: reason, p_direction: direction,
    p_expected_balance: asText(expectedBalance), p_expected_version: expectedVersion,
    p_packages: packages, p_evidence: evidence, p_reconciliation_request: reconcileKey,
  })
  if (error) {
    const message = ['PGRST202', '42883'].includes(error.code)
      ? 'Verified package adjustments are unavailable until the reviewed database contract is installed.'
      : error.code === 'PT409' ? 'The package balance or verification changed. Refresh inventory and check the physical count.'
      : error.code === '22023' ? 'The package contents must exactly match the adjusted stock. Check your physical evidence.'
      : error.code === '42501' ? 'Active Super Admin authorization is required.'
      : error.code === '23505' ? 'This request ID was already used for different evidence.'
      : 'The adjustment outcome is uncertain. Retry with the same request identifiers.'
    return fail(message, key)
  }
  if (!data || typeof data !== 'object' || Array.isArray(data) ||
      data.branch_id !== branchId || data.inventory_item_id !== itemId ||
      typeof data.quantity_on_hand !== 'number' ||
      typeof data.already_applied !== 'boolean' ||
      typeof data.reconciliation_version !== 'number') {
    return fail('The adjustment outcome could not be confirmed. Retry the same saved request.', key)
  }
  const refreshed = await supabase.rpc('get_super_admin_inventory', { p_branch_id: branchId })
  try {
    if (refreshed.error) throw new Error('Unreadable inventory')
    const current = parseInventorySnapshot(refreshed.data, branchId).items.find(x => x.inventory_item_id === itemId)
    if (!current || current.quantity_on_hand !== data.quantity_on_hand ||
      current.logical_packages?.contract_version !== 1 ||
      current.logical_packages?.status !== 'verified' ||
      current.logical_packages.version !== data.reconciliation_version) {
      throw new Error('Package evidence not current')
    }
  } catch {
    return fail('The adjustment may have been recorded, but current package verification was not confirmed. Refresh inventory before retrying.', key)
  }
  revalidatePath('/super-admin/inventory')
  revalidatePath('/staff/inventory')
  return {
    status: 'success',
    idempotencyKey: randomUUID(),
    message: data.already_applied
      ? 'The prior adjustment and package reconciliation were confirmed; no duplicate stock movement.'
      : 'Manual adjustment recorded and physical package verification preserved.',
  }
}
