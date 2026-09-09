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

function errorState(message: string, idempotencyKey: string | null): RestockActionState {
  return { status: 'error', message, quantityOnHand: null, idempotencyKey }
}

export async function restockBranchInventoryAction(
  previousState: RestockActionState,
  formData: FormData,
): Promise<RestockActionState> {
  const inventoryItemId = readText(formData, 'inventory_item_id')
  const idempotencyKey = readText(formData, 'idempotency_key')
  const quantityText = readText(formData, 'quantity')
  const reason = readText(formData, 'reason')

  if (!uuidPattern.test(inventoryItemId) || !uuidPattern.test(idempotencyKey)) {
    return errorState(
      'This restock request is invalid. Refresh the page and try again.',
      previousState.idempotencyKey,
    )
  }

  if (!/^(?:\d+(?:\.\d{1,4})?|\.\d{1,4})$/.test(quantityText)) {
    return errorState(
      'Enter a positive restock quantity with up to four decimal places.',
      idempotencyKey,
    )
  }

  const quantity = Number(quantityText)
  if (!Number.isFinite(quantity) || quantity <= 0 || quantity > 9_999_999_999.9999) {
    return errorState('Enter a positive restock quantity within the supported range.', idempotencyKey)
  }

  if (reason.length > 200) {
    return errorState('The restock note must be 200 characters or fewer.', idempotencyKey)
  }

  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('restock_branch_inventory', {
    p_inventory_item_id: inventoryItemId,
    p_quantity: quantityText,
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

  revalidatePath('/staff/inventory')
  revalidatePath('/staff/inventory-transactions')

  return {
    status: 'success',
    message: result?.already_applied === true
      ? 'This restock was already recorded. The balance was not increased again.'
      : 'Restock recorded successfully.',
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

  if (!/^(?:\d+(?:\.\d{1,4})?|\.\d{1,4})$/.test(quantityText)) {
    return errorState(
      'Enter a positive adjustment quantity with up to four decimal places.',
      idempotencyKey,
    )
  }

  const quantity = Number(quantityText)
  if (!Number.isFinite(quantity) || quantity <= 0 || quantity > 9_999_999_999.9999) {
    return errorState('Enter a positive adjustment quantity within the supported range.', idempotencyKey)
  }

  if (!reason) {
    return errorState('Enter a reason for this inventory correction.', idempotencyKey)
  }

  if (reason.length > 200) {
    return errorState('The adjustment reason must be 200 characters or fewer.', idempotencyKey)
  }

  const quantityDelta = direction === 'decrease' ? `-${quantityText}` : quantityText
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('adjust_branch_inventory', {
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
