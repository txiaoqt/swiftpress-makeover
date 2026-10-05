'use server'

import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseTarpaulinCatalog, parseTarpaulinCost, tarpaulinUuid, type TarpaulinSelection } from '../../../../../lib/order/registered-customer-tarpaulin'

export async function saveTarpaulinConfiguration(submissionId: string, input: TarpaulinSelection) {
  if (!tarpaulinUuid.test(submissionId) || !input || !tarpaulinUuid.test(input.size_id) || !tarpaulinUuid.test(input.material_id) ||
    !Number.isSafeInteger(input.quantity) || input.quantity < 1 || typeof input.landscape !== 'boolean' || typeof input.hemming !== 'boolean' || typeof input.layout_design !== 'boolean') {
    return { error: 'Choose a valid Tarpaulin configuration.' }
  }
  if (input.layout_design_instructions != null && typeof input.layout_design_instructions !== 'string') return { error: 'Enter valid Layout / Design instructions.' }
  const instructions = input.layout_design ? input.layout_design_instructions?.normalize('NFKC').trim() || null : null
  if (instructions && Array.from(instructions).length > 1000) return { error: 'Layout / Design instructions must be at most 1000 characters.' }
  const { supabase } = await requireRegisteredCustomer()
  const parameters = {
    p_submission_id: submissionId, p_size_id: input.size_id, p_material_id: input.material_id,
    p_landscape: input.landscape, p_quantity: input.quantity, p_eyelets: input.eyelets,
    p_hemming: input.hemming, p_layout: input.layout_design,
  }
  let saved = await supabase.rpc('set_registered_customer_tarpaulin_config_with_instructions', { ...parameters, p_layout_instructions: instructions })
  if (saved.error && ['PGRST202', '42883'].includes(saved.error.code)) {
    if (input.layout_design && instructions) return { error: 'Layout / Design instructions are temporarily unavailable while SwiftPress is updating. Please try again shortly.' }
    saved = await supabase.rpc('set_registered_customer_tarpaulin_configuration', parameters)
  }
  if (saved.error || !parseTarpaulinCatalog(saved.data)) return { error: 'Your selections or validated artwork are unavailable. Check the upload and current options, then try again.' }
  const result = await supabase.rpc('calculate_registered_customer_tarpaulin_cost', { p_submission_id: submissionId })
  if (result.error || !parseTarpaulinCost(result.data)) return { error: 'The authoritative price could not be calculated. Please refresh and try again.' }
  return { reviewPath: `/order/draft/${submissionId}/review` }
}
