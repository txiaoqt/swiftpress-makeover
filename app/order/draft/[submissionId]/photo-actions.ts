'use server'

import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { isValidPhotoAddOnSelection, parsePhotoConfiguration, parsePhotoCostPreview, type PhotoAddOnCode, type PhotoMaterial, type PhotoMode } from '../../../../lib/order/registered-customer-photo-print'
import { normalizeRegisteredCustomerSubmissionId, registeredCustomerReviewPath } from '../../../../lib/order/registered-customer-submission'

export type SavePhotoConfigurationInput = {
  mode: PhotoMode
  optionCode: string
  material: PhotoMaterial | null
  quantity: number
  addOns: PhotoAddOnCode[]
  nameToDisplay: string | null
}

export type SavePhotoConfigurationResult =
  | { status: 'success'; reviewPath: string }
  | { status: 'error'; message: string }

export async function savePhotoConfiguration(
  submissionId: unknown,
  input: SavePhotoConfigurationInput,
): Promise<SavePhotoConfigurationResult> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!normalized || !input || (input.mode !== 'package' && input.mode !== 'loose_print') ||
      typeof input.optionCode !== 'string' || !Number.isSafeInteger(input.quantity) || input.quantity < 1 ||
      !Array.isArray(input.addOns)) return { status: 'error', message: 'Choose a valid Photo Print configuration.' }
  if (!isValidPhotoAddOnSelection(input.addOns)) {
    return { status: 'error', message: 'Formal Attire and Toga cannot be selected together.' }
  }

  const { supabase } = await requireRegisteredCustomer()
  const saved = await supabase.rpc('set_registered_customer_photo_print_configuration', {
    p_submission_id: normalized,
    p_mode: input.mode,
    p_option_code: input.optionCode,
    p_material: input.material,
    p_quantity: input.quantity,
    p_add_ons: input.addOns,
    p_name_to_display: input.nameToDisplay,
  })
  if (saved.error || !parsePhotoConfiguration(saved.data)) {
    return {
      status: 'error',
      message: saved.error?.message.includes('Name to Display')
        ? 'Enter the Name to Display exactly as it should be printed.'
        : saved.error?.message.includes('valid customer photo')
          ? 'Upload one valid JPG or PNG photo before reviewing the order.'
          : 'SwiftPress could not save this Photo Print configuration. Review the selections and try again.',
    }
  }

  const cost = await supabase.rpc('calculate_registered_customer_photo_print_cost', { p_submission_id: normalized })
  if (cost.error || !parsePhotoCostPreview(cost.data)) {
    return { status: 'error', message: 'SwiftPress could not calculate the authoritative Photo Print price.' }
  }
  return { status: 'success', reviewPath: registeredCustomerReviewPath(normalized) }
}
