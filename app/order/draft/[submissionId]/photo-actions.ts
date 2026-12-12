'use server'

import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { isValidPhotoAddOnSelection, parsePhotoConfiguration, parsePhotoCostPreview, type PhotoAddOnCode, type PhotoMaterial, type PhotoMode } from '../../../../lib/order/registered-customer-photo-print'
import { normalizeRegisteredCustomerSubmissionId, registeredCustomerReviewPath } from '../../../../lib/order/registered-customer-submission'

export type SavePhotoConfigurationInput = {
  expectedRevision?: string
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
  const saved = await supabase.rpc(input.expectedRevision ? 'registered_photo_preferences' : 'set_registered_customer_photo_print_configuration', input.expectedRevision ? {
    p_submission_id: normalized, p_expected_revision: input.expectedRevision,
    p_preferences: {mode:input.mode,option_code:input.optionCode,material:input.material,quantity:input.quantity,add_ons:input.addOns,name_to_display:input.nameToDisplay},
  } : {
    p_submission_id: normalized,
    p_mode: input.mode,
    p_option_code: input.optionCode,
    p_material: input.material,
    p_quantity: input.quantity,
    p_add_ons: input.addOns,
    p_name_to_display: input.nameToDisplay,
  })
  const configuration = parsePhotoConfiguration(saved.data)
  if (saved.error || !configuration || configuration.submission_id !== normalized || (input.expectedRevision && configuration.photo_preferences_version !== 1)) {
    return {
      status: 'error',
      message: saved.error?.code === 'PT409' ? 'Photo preferences changed in another tab. Reload this draft before saving again.' : saved.error?.message?.includes('Name to Display')
        ? 'Enter the Name to Display exactly as it should be printed.'
        : saved.error?.message?.includes('valid customer photo')
          ? 'Upload one valid JPG or PNG photo before reviewing the order.'
          : 'SwiftPress could not save this Photo Print configuration. Review the selections and try again.',
    }
  }

  if (input.expectedRevision || configuration.file?.validation_status !== 'valid') return { status: 'success', reviewPath: registeredCustomerReviewPath(normalized) }
  const cost = await supabase.rpc('calculate_registered_customer_photo_print_cost', { p_submission_id: normalized })
  if (cost.error || !parsePhotoCostPreview(cost.data)) {
    return { status: 'error', message: 'SwiftPress could not calculate the authoritative Photo Print price.' }
  }
  return { status: 'success', reviewPath: registeredCustomerReviewPath(normalized) }
}

/** Calculate only after persisted preferences meet a validated photo. Never saves browser edits. */
export async function completeRegisteredPhotoQuote(id:string):Promise<boolean> {
  const normalized=normalizeRegisteredCustomerSubmissionId(id)
  if(!normalized)return false
  const {supabase}=await requireRegisteredCustomer()
  const {data,error}=await supabase.rpc('get_registered_customer_photo_print_configuration',{p_submission_id:normalized})
  const c=!error&&parsePhotoConfiguration(data)
  if(!c||!c.selected_option_code||c.file?.validation_status!=='valid')return false
  const result=await supabase.rpc('calculate_registered_customer_photo_print_cost',{p_submission_id:normalized})
  return !result.error&&!!parsePhotoCostPreview(result.data)
}
