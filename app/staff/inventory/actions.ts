'use server'

import { randomUUID } from 'node:crypto'

import { revalidatePath } from 'next/cache'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'

export type RestockActionState = {
  status: 'idle' | 'error' | 'success'
  message: string
  quantityOnHand: number | null
  idempotencyKey: string | null
}

export type AdjustmentActionState = RestockActionState

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

function readText(formData: FormData, name: string) {
  const value = formData.get(name)
  return typeof value === 'string' ? value.trim() : ''
}

function validUnitContract(item: Record<string, unknown>) {
  return !Object.prototype.hasOwnProperty.call(item, 'unit_contract_version') || item.unit_contract_version === 1
}

function errorState(message: string, idempotencyKey: string | null): RestockActionState {
  return { status: 'error', message, quantityOnHand: null, idempotencyKey }
}

const numericScaleDigits = 4
const oneScaled = '10000'
const maximumCanonicalQuantity = '99999999999999'

function fixedFour(value: unknown): string | null {
  const text = typeof value === 'string'
    ? value
    : typeof value === 'number' && Number.isFinite(value)
      ? value.toString()
      : ''
  const match = /^(\d+)(?:\.(\d{1,4}))?$/.exec(text)
  if (!match) return null
  return `${match[1]}${(match[2] ?? '').padEnd(numericScaleDigits, '0')}`.replace(/^0+(?=\d)/, '')
}

function fixedFourText(value: string) {
  const padded = value.padStart(numericScaleDigits + 1, '0')
  const whole = padded.slice(0, -numericScaleDigits).replace(/^0+(?=\d)/, '')
  const fraction = padded.slice(-numericScaleDigits).replace(/0+$/, '')
  return fraction ? `${whole}.${fraction}` : whole
}

function decimalIntegerGreaterThan(value: string, maximum: string) {
  return value.length > maximum.length || (value.length === maximum.length && value > maximum)
}

function multiplyDecimalIntegers(left: string, right: string) {
  const result = Array<number>(left.length + right.length).fill(0)
  for (let leftIndex = left.length - 1; leftIndex >= 0; leftIndex -= 1) {
    for (let rightIndex = right.length - 1; rightIndex >= 0; rightIndex -= 1) {
      const resultIndex = leftIndex + rightIndex + 1
      const product = Number(left[leftIndex]) * Number(right[rightIndex]) + result[resultIndex]
      result[resultIndex] = product % 10
      result[resultIndex - 1] += Math.floor(product / 10)
    }
  }
  return result.join('').replace(/^0+(?=\d)/, '')
}

function readableUnit(value: string, quantity: string) {
  const labels: Record<string, [string,string]> = { square_foot: ['square foot','square feet'], linear_foot: ['linear foot','linear feet'], pack: ['package','packages'] }
  const label = value.replaceAll('_', ' ')
  return (labels[value] ?? [label, `${label}s`])[quantity === oneScaled ? 0 : 1]
}

function formattedQuantity(value: string) {
  const [wholeText, fraction = ''] = fixedFourText(value).split('.')
  const whole = new Intl.NumberFormat('en-PH').format(Number(wholeText))
  return fraction ? `${whole}.${fraction}` : whole
}

export async function restockBranchInventoryAction(
  previousState: RestockActionState,
  formData: FormData,
): Promise<RestockActionState> {
  const inventoryItemId = readText(formData, 'inventory_item_id')
  const idempotencyKey = readText(formData, 'idempotency_key')
  const quantityText = readText(formData, 'quantity')
  const selectedUnit = readText(formData, 'stock_unit')
  const reason = readText(formData, 'reason')

  if (!uuidPattern.test(inventoryItemId) || !uuidPattern.test(idempotencyKey)) {
    return errorState(
      'This restock request is invalid. Refresh the page and try again.',
      previousState.idempotencyKey,
    )
  }

  if (!/^\d+$/.test(quantityText)) {
    return errorState(
      'Enter a positive whole restock quantity.',
      idempotencyKey,
    )
  }

  const enteredQuantity = fixedFour(quantityText)
  if (enteredQuantity === null || !/[1-9]/.test(enteredQuantity)
      || decimalIntegerGreaterThan(enteredQuantity, maximumCanonicalQuantity)) {
    return errorState('Enter a positive restock quantity within the supported range.', idempotencyKey)
  }

  if (reason.length > 200) {
    return errorState('The restock note must be 200 characters or fewer.', idempotencyKey)
  }

  const { supabase, branchId } = await requireBranchAdmin()
  const { data: inventoryData, error: inventoryError } = await supabase.rpc('get_branch_inventory')
  const trustedItem = !inventoryError && Array.isArray(inventoryData)
    ? inventoryData.find((entry) => (
      typeof entry === 'object'
      && entry !== null
      && (entry as Record<string, unknown>).inventory_item_id === inventoryItemId
    )) as Record<string, unknown> | undefined
    : undefined

  if (!trustedItem || typeof trustedItem.base_unit !== 'string'
      || (trustedItem.reporting_unit !== null && typeof trustedItem.reporting_unit !== 'string')) {
    return errorState('This inventory item is no longer available for your branch.', idempotencyKey)
  }

  const baseUnit = trustedItem.base_unit
  if (!validUnitContract(trustedItem)) {
    return errorState('The inventory unit contract could not be verified. Refresh and retry.', idempotencyKey)
  }
  const reportingUnit = trustedItem.reporting_unit
  const conversion = fixedFour(trustedItem.units_per_reporting_unit)
  if (selectedUnit !== baseUnit && (reportingUnit === null || selectedUnit !== reportingUnit)) {
    return errorState('Choose an available restock unit for this item.', idempotencyKey)
  }

  let baseQuantity = enteredQuantity
  if (selectedUnit !== baseUnit && selectedUnit === reportingUnit) {
    if (conversion === null || !/[1-9]/.test(conversion)) {
      return errorState('The configured reporting-unit conversion is unavailable.', idempotencyKey)
    }
    const product = multiplyDecimalIntegers(enteredQuantity, conversion)
    const paddedProduct = product.padStart(numericScaleDigits + 1, '0')
    if (!paddedProduct.endsWith('0'.repeat(numericScaleDigits))) {
      return errorState(
        'This quantity cannot be represented safely in the inventory base unit.',
        idempotencyKey,
      )
    }
    baseQuantity = paddedProduct.slice(0, -numericScaleDigits).replace(/^0+(?=\d)/, '')
  }

  if (!/[1-9]/.test(baseQuantity)
      || decimalIntegerGreaterThan(baseQuantity, maximumCanonicalQuantity)) {
    return errorState('The converted restock quantity is outside the supported range.', idempotencyKey)
  }

  const baseQuantityText = fixedFourText(baseQuantity)
  const { data, error } = trustedItem.unit_contract_version === 1
    ? await supabase.rpc('restock_physical_inventory_unit', { p_branch_id: branchId, p_item_id: inventoryItemId, p_unit: selectedUnit, p_quantity: quantityText, p_request_id: idempotencyKey, p_reason: reason || null })
    : await supabase.rpc('restock_branch_inventory', {
    p_inventory_item_id: inventoryItemId,
    p_quantity: baseQuantityText,
    p_idempotency_key: idempotencyKey,
    p_reason: reason || null,
  })

  if (error) {
    if (error.code === '22023') {
      return errorState('Check the restock quantity and note, then try again.', idempotencyKey)
    }

    if (error.code === '23505') {
      return errorState(
        'This restock request conflicts with an earlier request. Refresh and try again.',
        randomUUID(),
      )
    }

    if (error.code === 'P0002') {
      return errorState('This inventory item is no longer available for your branch.', idempotencyKey)
    }

    return errorState('Inventory could not be restocked. Your balance was not changed.', idempotencyKey)
  }

  const result = typeof data === 'object' && data !== null ? data as Record<string, unknown> : null
  const updatedBalance = result && typeof result.quantity_on_hand === 'number'
    ? result.quantity_on_hand
    : Number(result?.quantity_on_hand)

  if (!Number.isFinite(updatedBalance)) {
    return errorState(
      'Inventory was updated, but the new balance could not be displayed. Refresh the page.',
      idempotencyKey,
    )
  }

  const confirmedBaseQuantity = trustedItem.unit_contract_version === 1 && result ? fixedFour(result.quantity_added) ?? baseQuantity : baseQuantity
  revalidatePath('/staff/inventory')
  revalidatePath('/staff/inventory-transactions')

  return {
    status: 'success',
    message: result?.already_applied === true
      ? 'This restock was already recorded. The balance was not increased again.'
      : `Restock recorded: ${formattedQuantity(enteredQuantity)} ${readableUnit(selectedUnit, enteredQuantity)} = ${formattedQuantity(confirmedBaseQuantity)} ${readableUnit(baseUnit, confirmedBaseQuantity)} added.`,
    quantityOnHand: updatedBalance,
    idempotencyKey: randomUUID(),
  }
}

export async function adjustBranchInventoryAction(
  previousState: AdjustmentActionState,
  formData: FormData,
): Promise<AdjustmentActionState> {
  const inventoryItemId = readText(formData, 'inventory_item_id')
  const idempotencyKey = readText(formData, 'idempotency_key')
  const direction = readText(formData, 'adjustment_direction')
  const quantityText = readText(formData, 'quantity')
  const reason = readText(formData, 'reason')

  if (!uuidPattern.test(inventoryItemId) || !uuidPattern.test(idempotencyKey)) {
    return errorState(
      'This adjustment request is invalid. Refresh the page and try again.',
      previousState.idempotencyKey,
    )
  }

  if (direction !== 'increase' && direction !== 'decrease') {
    return errorState('Choose whether to increase or decrease the recorded balance.', idempotencyKey)
  }

  if (!/^\d+$/.test(quantityText)) {
    return errorState(
      'Enter a positive whole adjustment quantity.',
      idempotencyKey,
    )
  }

  const enteredMagnitude = fixedFour(quantityText)
  if (enteredMagnitude === null || !/[1-9]/.test(enteredMagnitude)
      || decimalIntegerGreaterThan(enteredMagnitude, maximumCanonicalQuantity)) {
    return errorState('Enter a positive adjustment quantity within the supported range.', idempotencyKey)
  }

  if (!reason) {
    return errorState('Enter a reason for this inventory correction.', idempotencyKey)
  }

  if (reason.length > 200) {
    return errorState('The adjustment reason must be 200 characters or fewer.', idempotencyKey)
  }

  const { supabase, branchId } = await requireBranchAdmin()
  const { data: inventory, error: inventoryError } = await supabase.rpc('get_branch_inventory')
  const item = !inventoryError && Array.isArray(inventory)
    ? inventory.find((entry) => entry?.inventory_item_id === inventoryItemId) : null
  if (!item || typeof item.base_unit !== 'string') {
    return errorState('The adjustment item is unavailable. Refresh and retry.', idempotencyKey)
  }
  const selectedUnit = readText(formData, 'adjustment_unit')
  if (!validUnitContract(item)) {
    return errorState('The inventory unit contract could not be verified. Refresh and retry.', idempotencyKey)
  }
  if (selectedUnit !== item.base_unit && (typeof item.reporting_unit !== 'string' || selectedUnit !== item.reporting_unit)) {
    return errorState('Choose an available adjustment unit for this item.', idempotencyKey)
  }
  let baseMagnitude = enteredMagnitude
  if (selectedUnit !== item.base_unit) {
    const conversion = fixedFour(item.units_per_reporting_unit)
    if (conversion === null || !/[1-9]/.test(conversion)) {
      return errorState('The configured reporting-unit conversion is unavailable.', idempotencyKey)
    }
    const product = multiplyDecimalIntegers(baseMagnitude, conversion).padStart(9, '0')
    const decimalBaseAllowed = item.unit_contract_version === 1 && ['meter', 'milliliter'].includes(item.base_unit)
    if (!product.endsWith(decimalBaseAllowed ? '0000' : '00000000')) {
      return errorState(decimalBaseAllowed
        ? 'The configured conversion must produce an exact base-unit adjustment within four decimal places. No rounding was applied.'
        : 'The configured conversion must produce a whole base-unit adjustment. No rounding was applied.', idempotencyKey)
    }
    baseMagnitude = product.slice(0, -4).replace(/^0+(?=\d)/, '')
  }
  if (!/[1-9]/.test(baseMagnitude) || decimalIntegerGreaterThan(baseMagnitude, maximumCanonicalQuantity)) {
    return errorState('The converted adjustment is outside the supported range.', idempotencyKey)
  }
  const quantityDelta = `${direction === 'decrease' ? '-' : ''}${fixedFourText(baseMagnitude)}`
  const { data, error } = item.unit_contract_version === 1
    ? await supabase.rpc('adjust_physical_inventory_unit', { p_branch_id: branchId, p_item_id: inventoryItemId, p_unit: selectedUnit, p_quantity: quantityText, p_request_id: idempotencyKey, p_reason: reason, p_direction: direction })
    : await supabase.rpc('adjust_branch_inventory', {
    p_inventory_item_id: inventoryItemId,
    p_quantity_delta: quantityDelta,
    p_idempotency_key: idempotencyKey,
    p_reason: reason,
  })

  if (error) {
    if (error.code === '22023') {
      return errorState('Check the adjustment quantity and reason, then try again.', idempotencyKey)
    }

    if (error.code === '22003') {
      return errorState(
        direction === 'decrease'
          ? 'This correction would reduce the balance below zero.'
          : 'This correction would exceed the supported inventory balance.',
        idempotencyKey,
      )
    }

    if (error.code === '23505') {
      return errorState(
        'This adjustment conflicts with an earlier request. Refresh and try again.',
        randomUUID(),
      )
    }

    if (error.code === 'P0002') {
      return errorState('This inventory item is no longer available for your branch.', idempotencyKey)
    }

    return errorState('Inventory could not be adjusted. Your balance was not changed.', idempotencyKey)
  }

  const result = typeof data === 'object' && data !== null ? data as Record<string, unknown> : null
  const updatedBalance = result && typeof result.quantity_on_hand === 'number'
    ? result.quantity_on_hand
    : Number(result?.quantity_on_hand)

  if (!Number.isFinite(updatedBalance)) {
    return errorState(
      'Inventory was adjusted, but the new balance could not be displayed. Refresh the page.',
      idempotencyKey,
    )
  }

  revalidatePath('/staff/inventory')
  revalidatePath('/staff/inventory-transactions')

  return {
    status: 'success',
    message: result?.already_applied === true
      ? 'This adjustment was already recorded. The balance was not changed again.'
      : 'Manual adjustment recorded successfully.',
    quantityOnHand: updatedBalance,
    idempotencyKey: randomUUID(),
  }
}
