'use server'

import { revalidatePath } from '@/web/invalidation'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { standardServices, type StandardService } from '../../../lib/staff/standard-operations'

type ActionState = { status: 'idle' | 'success' | 'error'; message: string }
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function startError(message: string | undefined) {
  if (message?.includes('SwiftPress Standard production capacity is full')) {
    return 'All Standard production slots are currently in use.'
  }
  if (message?.includes('Only the next eligible Standard order may start Processing')) {
    return 'This order is not next in the production queue.'
  }
  return 'This Standard order cannot be started right now. Refresh the queue and try again.'
}

function inputs(formData: FormData): { orderId: string; serviceCode: StandardService } | null {
  const orderId = formData.get('order_id')
  const serviceCode = formData.get('service_code')
  return typeof orderId === 'string' && uuidPattern.test(orderId) && typeof serviceCode === 'string' && standardServices.includes(serviceCode as StandardService)
    ? { orderId, serviceCode: serviceCode as StandardService } : null
}

function revalidateStaffOrder(orderId: string) {
  revalidatePath('/staff/standard-operations')
  revalidatePath('/staff/job-batches')
  revalidatePath('/staff/orders')
  revalidatePath(`/staff/orders/${orderId}`)
}

export async function startStandardOrderAction(_state: ActionState, formData: FormData): Promise<ActionState> {
  const value = inputs(formData)
  if (!value) return { status: 'error', message: 'The selected Standard order is invalid.' }
  const rpcNames = {
    bw_print: 'start_next_bw_print_order', colored_print: 'start_next_standard_colored_print_order',
    book_binding: 'start_next_book_binding_order', photo_print: 'start_next_photo_print_order',
  } as const
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc(rpcNames[value.serviceCode], { p_order_id: value.orderId })
  if (error) return { status: 'error', message: startError(error.message) }
  revalidateStaffOrder(value.orderId)
  return { status: 'success', message: 'Processing started.' }
}

export async function markStandardOrderReadyAction(_state: ActionState, formData: FormData): Promise<ActionState> {
  const value = inputs(formData)
  if (!value) return { status: 'error', message: 'The selected Standard order is invalid.' }
  const rpcNames = {
    bw_print: 'mark_bw_print_order_ready', colored_print: 'mark_colored_print_order_ready',
    book_binding: 'mark_book_binding_order_ready', photo_print: 'mark_photo_print_order_ready',
  } as const
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc(rpcNames[value.serviceCode], { p_order_id: value.orderId })
  if (error) return { status: 'error', message: 'The order could not be marked Ready for Claiming.' }
  revalidateStaffOrder(value.orderId)
  return { status: 'success', message: 'Order marked Ready for Claiming.' }
}
