'use server'

import { revalidatePath } from '@/web/invalidation'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { parseTarpaulinQueue, tarpaulinUuid } from '../../../lib/order/registered-customer-tarpaulin'

type ActionState = { status: 'idle' | 'success' | 'error'; message: string }

export async function startTarpaulinOrderAction(_state: ActionState, formData: FormData): Promise<ActionState> {
  const value = formData.get('order_id')
  if (typeof value !== 'string' || !tarpaulinUuid.test(value)) {
    return { status: 'error', message: 'The selected Tarpaulin order is invalid.' }
  }
  const id = value
  const { supabase } = await requireBranchAdmin()
  const queueResult = await supabase.rpc('get_branch_tarpaulin_queue')
  const queue = queueResult.error ? null : parseTarpaulinQueue(queueResult.data)
  const order = queue?.find((item) => item.id === id)
  if (!order) return { status: 'error', message: 'This order is no longer eligible to start. Refresh the queue and try again.' }
  if (!order.artwork.production_ready) {
    return { status: 'error', message: 'This artwork is not ready for production yet.' }
  }
  if (order.inventory.some((item) => !item.sufficient)) {
    return { status: 'error', message: 'Required materials are insufficient. Check Inventory.' }
  }
  const { error } = await supabase.rpc('start_next_tarpaulin_order', { p_order_id: id })
  if (error) {
    if (error.message.includes('Tarpaulin lane already has a Processing order')) {
      return { status: 'error', message: 'Another Tarpaulin order is already in production. Mark it Ready before starting the next order.' }
    }
    if (error.message.includes('Only the next eligible Tarpaulin order may start Processing')) {
      return { status: 'error', message: 'This order is not next in the Tarpaulin production queue.' }
    }
    if (error.code === '23514' || error.message.includes('Insufficient inventory')) {
      return { status: 'error', message: 'Required materials are insufficient. Check Inventory.' }
    }
    return { status: 'error', message: 'This order is no longer eligible to start. Refresh the queue and try again.' }
  }
  revalidatePath('/staff/tarpaulin')
  revalidatePath(`/staff/tarpaulin/${id}`)
  return { status: 'success', message: 'Tarpaulin production started.' }
}
export async function markTarpaulinReadyAction(_state: ActionState, formData: FormData): Promise<ActionState> {
  const value = formData.get('order_id')
  if (typeof value !== 'string' || !tarpaulinUuid.test(value)) {
    return { status: 'error', message: 'The selected Tarpaulin order is invalid.' }
  }
  const id = value
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('mark_tarpaulin_order_ready', { p_order_id: id })
  if (error) return { status: 'error', message: 'The order could not be marked Ready for Claiming. Refresh and try again.' }
  revalidatePath('/staff/tarpaulin')
  revalidatePath(`/staff/tarpaulin/${id}`)
  return { status: 'success', message: 'Order marked Ready for Claiming.' }
}
