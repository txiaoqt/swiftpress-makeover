'use server'

import { revalidatePath } from '@/web/invalidation'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function orderId(formData: FormData) {
  const value = formData.get('order_id')
  if (typeof value !== 'string' || !uuidPattern.test(value)) throw new Error('Invalid order.')
  return value
}

export async function startColoredPrintOrderAction(formData: FormData) {
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('start_next_standard_colored_print_order', { p_order_id: orderId(formData) })
  if (error) throw new Error('The order could not be started. Verify it is next in the Standard queue.')
  revalidatePath('/staff/colored-print')
}

export async function markColoredPrintReadyAction(formData: FormData) {
  const { supabase } = await requireBranchAdmin()
  const { error } = await supabase.rpc('mark_colored_print_order_ready', { p_order_id: orderId(formData) })
  if (error) throw new Error('The order could not be marked Ready for Claiming.')
  revalidatePath('/staff/colored-print')
}
