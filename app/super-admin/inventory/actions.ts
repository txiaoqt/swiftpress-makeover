'use server'

import { randomUUID } from 'node:crypto'

import { revalidatePath } from 'next/cache'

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
function validResult(data: unknown, branchId: string, itemId: string): data is { already_applied: boolean } {
  if (!data || typeof data !== 'object' || Array.isArray(data)) return false
  const result = data as Record<string, unknown>
  const balance = result.quantity_on_hand
  return result.branch_id === branchId && result.inventory_item_id === itemId &&
    typeof result.already_applied === 'boolean' && typeof balance === 'number' &&
    Number.isFinite(balance) && balance >= 0 && balance <= 9999999999.9999
}
function failureMessage(code: string | undefined, operation: 'restock' | 'adjustment' | 'threshold') {
  if (code === '42501') return 'Your Super Admin access is no longer active.'
  if (code === 'P0002') return 'The branch, item, or balance is no longer available. Refresh the page.'
  if (code === '22003') return 'The resulting balance would be outside the supported range.'
  if (code === '40001') return 'The threshold changed. Refresh and retry.'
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
  const unit = read(form, 'stock_unit')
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
  if (unit !== item.base_unit && (item.reporting_unit === null || unit !== item.reporting_unit)) {
    return fail('Choose an available restock unit.', key)
  }
  let baseQuantity = quantity
  if (unit !== item.base_unit && unit === item.reporting_unit) {
    const conversion = decimal(String(item.units_per_reporting_unit))
    if (conversion === null || conversion <= BigInt(0)) return fail('The configured conversion is unavailable.', key)
    const product = quantity * conversion
    if (product % BigInt(10000) !== BigInt(0)) return fail('The converted quantity needs more than four base-unit decimals.', key)
    baseQuantity = product / BigInt(10000)
  }
  if (baseQuantity <= BigInt(0) || baseQuantity > maxScaled) return fail('The converted quantity is outside the supported range.', key)
  const { data, error } = await supabase.rpc('restock_super_admin_branch_inventory', {
    p_branch_id: branchId, p_inventory_item_id: itemId, p_quantity: asText(baseQuantity),
    p_idempotency_key: key, p_reason: reason || null,
  })
  if (error) return fail(failureMessage(error.code, 'restock'), error.code === '23505' ? randomUUID() : key)
  if (!validResult(data, branchId, itemId)) {
    return fail('The result could not be confirmed. Retry this request.', key)
  }
  revalidatePath('/super-admin/inventory')
  return { status: 'success', idempotencyKey: randomUUID(), message: data.already_applied
    ? 'This restock was already recorded. The balance was not increased again.'
    : `Restock recorded: ${asText(baseQuantity)} ${item.base_unit.replaceAll('_', ' ')} added.` }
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
  const selectedUnit = read(form, 'adjustment_unit')
  if (selectedUnit !== item.base_unit && (item.reporting_unit === null || selectedUnit !== item.reporting_unit)) {
    return fail('Choose an available adjustment unit.', key)
  }
  let baseMagnitude = magnitude
  if (selectedUnit !== item.base_unit) {
    const conversion = decimal(String(item.units_per_reporting_unit))
    if (conversion === null || conversion <= BigInt(0)) return fail('The configured conversion is unavailable.', key)
    const product = magnitude * conversion
    if (product % BigInt(100000000) !== BigInt(0)) {
      return fail('The configured conversion must produce a whole base-unit adjustment. No rounding was applied.', key)
    }
    baseMagnitude = product / BigInt(10000)
  }
  if (baseMagnitude <= BigInt(0) || baseMagnitude > maxScaled) return fail('The converted adjustment is outside the supported range.', key)
  const { data, error } = await supabase.rpc('adjust_super_admin_branch_inventory', {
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
  const target = whole(read(form, 'target_threshold'))
  if (!uuid.test(branchId) || !uuid.test(itemId) || expected === null || target === null) {
    return { status: 'error', message: 'Enter a valid whole nonnegative threshold.' }
  }
  const { data, error } = await supabase.rpc('set_super_admin_inventory_minimum_threshold', {
    p_branch_id: branchId, p_inventory_item_id: itemId,
    p_expected_minimum_threshold: asText(expected), p_target_minimum_threshold: asText(target),
  })
  if (error) return { status: 'error', message: failureMessage(error.code, 'threshold') }
  if (!data || typeof data !== 'object' || Array.isArray(data) || data.branch_id !== branchId ||
    data.inventory_item_id !== itemId || data.minimum_threshold !== Number(asText(target))) {
    return { status: 'error', message: 'The threshold result could not be confirmed. Refresh the page.' }
  }
  revalidatePath('/super-admin/inventory')
  return { status: 'success', message: 'Minimum threshold updated. Stock quantity was unchanged.' }
}


export async function configurePhysicalInkAction(_state: ThresholdActionState, form: FormData): Promise<ThresholdActionState> {
  const { supabase } = await requireSuperAdmin()
  const requestId = read(form, 'request_id')
  const codes = ['black_ink','cyan_ink','magenta_ink','yellow_ink'] as const
  const configuration: Record<string, unknown> = {}
  if (!uuid.test(requestId)) return { status: 'error', message: 'Invalid cutover request. Refresh and retry.' }
  for (const code of codes) {
    const capacity = whole(read(form, `${code}_bottle_ml`))
    const threshold = whole(read(form, `${code}_minimum_threshold_ml`))
    if (capacity === null || capacity <= BigInt(0) || threshold === null) return { status: 'error', message: 'Enter each bottle capacity and whole-mL minimum threshold.' }
    configuration[code] = { bottle_ml: asText(capacity), minimum_threshold_ml: asText(threshold) }
  }
  for (const field of ['black_ml_per_coverage_equivalent','equal_cmy_ml_per_channel_coverage_equivalent']) {
    const calibration = decimal(read(form, field))
    if (calibration === null || calibration <= BigInt(0)) return { status: 'error', message: 'Enter both positive provisional coverage calibrations, with up to four decimal places.' }
    configuration[field] = asText(calibration)
  }
  const inventory = await supabase.rpc('get_super_admin_inventory', { p_branch_id: null })
  if (inventory.error || !inventory.data || !Array.isArray(inventory.data.branches)) return { status: 'error', message: 'Unable to verify all current branches.' }
  const openings: Array<Record<string,string>> = []
  for (const branch of inventory.data.branches) {
    if (!branch || !uuid.test(branch.id)) return { status: 'error', message: 'Invalid branch response.' }
    const opening: Record<string,string> = { branch_id: branch.id }
    for (const code of codes) {
      const quantity = whole(read(form, `${branch.id}_${code}`))
      if (quantity === null) return { status: 'error', message: 'Enter explicit whole-mL opening stock for every ink in every branch. Refresh if the branch list changed.' }
      opening[code] = asText(quantity)
    }
    openings.push(opening)
  }
  const { data, error } = await supabase.rpc('configure_super_admin_physical_ink_cutover', { p_configuration: configuration, p_branch_openings: openings, p_request_id: requestId })
  if (error || data?.activated !== true || data?.request_id !== requestId) return { status: 'error', message: error?.code === '55000' ? 'Physical ink is already active or its opening state changed. Refresh and inspect the ledger.' : 'Physical ink cutover could not be confirmed. Verify the configuration and refresh.' }
  revalidatePath('/super-admin/inventory')
  revalidatePath('/staff/inventory')
  revalidatePath('/staff/inventory-transactions')
  return { status: 'success', message: 'Physical ink activated atomically. Explicit openings are recorded as System ledger movements; legacy history is retained.' }
}
