'use server'

import { revalidatePath } from '@/web/invalidation'
import QRCode from 'qrcode'

import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'

export type ConfirmWalkInPaymentState = {
  status: 'idle' | 'error' | 'success'
  message: string
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const standardServices = ['bw_print', 'colored_print', 'book_binding', 'photo_print'] as const
type StandardService = typeof standardServices[number]
type RecoveryState = {
  orderId: string
  orderReference: string
  serviceCode: StandardService
  generationNumber: number
}

export type WalkInClaimRecoveryActionState =
  | { status: 'idle' | 'error'; message: string; credential: null }
  | { status: 'success'; message: string; credential: RecoveryState & { token: string; qrDataUrl: string | null } }

function record(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function parseRecoveryState(value: unknown): RecoveryState | null {
  if (!record(value) || typeof value.order_id !== 'string' || !uuidPattern.test(value.order_id) ||
      typeof value.order_reference !== 'string' || value.order_reference.trim() === '' ||
      typeof value.service_code !== 'string' ||
      !standardServices.includes(value.service_code as StandardService) ||
      !Number.isSafeInteger(value.generation_number) || (value.generation_number as number) < 1) return null
  return {
    orderId: value.order_id, orderReference: value.order_reference,
    serviceCode: value.service_code as StandardService,
    generationNumber: value.generation_number as number,
  }
}

export async function getWalkInClaimRecoveryState(orderId: string): Promise<RecoveryState | null> {
  if (!uuidPattern.test(orderId)) return null
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_admin_walk_in_claim_recovery_state', {
    p_order_id: orderId,
  })
  if (error?.code === 'P0002') return null
  if (error) throw new Error('SwiftPress could not check Guest claim recovery availability.')
  const state = parseRecoveryState(data)
  if (!state || state.orderId !== orderId) throw new Error('SwiftPress received an invalid Guest claim recovery state.')
  return state
}

export async function regenerateWalkInClaimCredentialAction(
  orderId: string,
  expectedGeneration: number,
  previousState: WalkInClaimRecoveryActionState,
  formData: FormData,
): Promise<WalkInClaimRecoveryActionState> {
  void previousState
  const fail = (message: string): WalkInClaimRecoveryActionState => ({ status: 'error', message, credential: null })
  if (!uuidPattern.test(orderId) || !Number.isSafeInteger(expectedGeneration) || expectedGeneration < 1 ||
      expectedGeneration >= 32767 || formData.get('confirmed') !== 'yes') {
    return fail('Confirm the customer evidence before regenerating this claim credential.')
  }

  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('regenerate_branch_admin_walk_in_claim_credential', {
    p_order_id: orderId, p_expected_generation: expectedGeneration,
  })
  if (error) return fail(error.code === 'PT409' || error.code === '40001' || error.code === 'P0002'
    ? 'This claim credential is no longer available at the displayed generation. Refresh the order.'
    : 'Claim credential regeneration could not be completed. Refresh the order and try again.')

  const state = parseRecoveryState(data)
  if (!state || state.orderId !== orderId || state.generationNumber !== expectedGeneration + 1 ||
      !record(data) || typeof data.token !== 'string' || !/^[0-9]{6}$/.test(data.token)) {
    return fail('The claim credential changed, but its response could not be verified. Refresh the order before taking another action.')
  }

  let qrDataUrl: string | null = null
  try {
    qrDataUrl = await QRCode.toDataURL(JSON.stringify({ order_id: state.orderId, token: data.token }), {
      margin: 1, width: 256, errorCorrectionLevel: 'M',
    })
  } catch {
    // The PIN remains valid even when QR rendering is unavailable.
  }

  revalidatePath('/staff/orders')
  revalidatePath(`/staff/orders/${orderId}`)
  revalidatePath('/staff/release-records')
  return { status: 'success', message: 'The previous claim credential is now invalid.',
    credential: { ...state, token: data.token, qrDataUrl } }
}

export async function confirmWalkInPaymentAction(
  orderId: string,
  previousState: ConfirmWalkInPaymentState,
  formData: FormData,
): Promise<ConfirmWalkInPaymentState> {
  void previousState
  void formData
  if (!uuidPattern.test(orderId)) {
    return { status: 'error', message: 'This order is unavailable for payment confirmation.' }
  }

  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('confirm_branch_admin_walk_in_payment', {
    p_order_id: orderId,
  })

  if (error) {
    return {
      status: 'error',
      message: error.code === '42501'
        ? 'This order is unavailable for payment confirmation.'
        : 'Payment could not be confirmed. Refresh the order and verify its payment details before trying again.',
    }
  }

  if (!data || typeof data !== 'object' || Array.isArray(data)) {
    return { status: 'error', message: 'Payment was processed, but its updated state could not be verified.' }
  }

  revalidatePath('/staff')
  revalidatePath('/staff/orders')
  revalidatePath(`/staff/orders/${orderId}`)

  return { status: 'success', message: 'Payment confirmed. The order is now in the Standard Queue.' }
}
