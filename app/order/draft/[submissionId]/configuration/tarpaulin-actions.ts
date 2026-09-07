'use server'

import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseTarpaulinCost, tarpaulinUuid, type TarpaulinSelection } from '../../../../../lib/order/registered-customer-tarpaulin'

export async function saveTarpaulinConfiguration(submissionId: string, input: TarpaulinSelection) {
  if (!tarpaulinUuid.test(submissionId) || !input || !tarpaulinUuid.test(input.size_id) || !tarpaulinUuid.test(input.material_id) ||
    !Number.isSafeInteger(input.quantity) || input.quantity < 1 || typeof input.landscape !== 'boolean' || typeof input.hemming !== 'boolean' || typeof input.layout_design !== 'boolean') {
    return { error: 'Choose a valid Tarpaulin configuration.' }
  }
  const { supabase } = await requireRegisteredCustomer()
  const saved = await supabase.rpc('set_registered_customer_tarpaulin_configuration', {
    p_submission_id: submissionId, p_size_id: input.size_id, p_material_id: input.material_id,
    p_landscape: input.landscape, p_quantity: input.quantity, p_eyelets: input.eyelets,
    p_hemming: input.hemming, p_layout: input.layout_design,
  })
  if (saved.error) return { error: 'Your selections or validated artwork are unavailable. Check the upload and current options, then try again.' }
  const result = await supabase.rpc('calculate_registered_customer_tarpaulin_cost', { p_submission_id: submissionId })
  if (result.error || !parseTarpaulinCost(result.data)) return { error: 'The authoritative price could not be calculated. Please refresh and try again.' }
  return { reviewPath: `/order/draft/${submissionId}/review` }
}
