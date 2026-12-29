'use server'

import { revalidatePath } from '@/web/invalidation'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const pinPattern = /^[0-9]{6,8}$/
const supportedServices = ['bw_print', 'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing'] as const
type ServiceCode = typeof supportedServices[number]

export type ClaimMode = 'qr' | 'pin'
export type ClaimInput = { mode: 'qr'; qrPayload: string } | { mode: 'pin'; pin: string }
export type MatchedClaimOrder = {
  id: string
  orderReference: string
  customerDisplayName: string
  orderType: 'registered' | 'walk_in'
  serviceCode: ServiceCode
  serviceDisplayName: string
  status: 'ready_for_claiming'
  branchName: string
  payment: { method: string; status: 'successful'; amount: number }
}
export type ClaimActionResult =
  | { ok: true; order: MatchedClaimOrder }
  | { ok: false; error: string }
export type ReleaseActionResult =
  | { ok: true; orderReference: string }
  | { ok: false; error: string; inventoryHelp?: boolean }

type JsonRecord = Record<string, unknown>
function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function parseQrPayload(value: unknown) {
  if (typeof value !== 'string' || value.length > 500) return null
  try {
    const payload: unknown = JSON.parse(value.trim())
    if (!isRecord(payload) || Object.keys(payload).sort().join(',') !== 'order_id,token' ||
        typeof payload.order_id !== 'string' || !uuidPattern.test(payload.order_id) ||
        typeof payload.token !== 'string' || !pinPattern.test(payload.token)) return null
    return { orderId: payload.order_id, token: payload.token }
  } catch {
    return null
  }
}

function parseMatchedOrder(value: unknown): MatchedClaimOrder | null {
  if (!isRecord(value) || value.matched !== true || typeof value.id !== 'string' || !uuidPattern.test(value.id) ||
      typeof value.order_reference !== 'string' || typeof value.customer_display_name !== 'string' ||
      (value.order_type !== 'registered' && value.order_type !== 'walk_in') ||
      typeof value.service_code !== 'string' || !supportedServices.includes(value.service_code as ServiceCode) ||
      typeof value.service_display_name !== 'string' || value.status !== 'ready_for_claiming' ||
      typeof value.branch_name !== 'string' || !isRecord(value.payment) ||
      value.payment.status !== 'successful' || typeof value.payment.method !== 'string') return null
  const amount = typeof value.payment.amount === 'number' ? value.payment.amount : Number(value.payment.amount)
  if (!Number.isFinite(amount)) return null
  return {
    id: value.id, orderReference: value.order_reference, customerDisplayName: value.customer_display_name,
    orderType: value.order_type, serviceCode: value.service_code as ServiceCode,
    serviceDisplayName: value.service_display_name, status: 'ready_for_claiming', branchName: value.branch_name,
    payment: { method: value.payment.method, status: 'successful', amount },
  }
}

function credential(input: ClaimInput) {
  if (!isRecord(input) || (input.mode !== 'qr' && input.mode !== 'pin')) return null
  if (input.mode === 'qr') {
    const parsed = parseQrPayload(input.qrPayload)
    return parsed ? { token: parsed.token, orderId: parsed.orderId, method: 'qr_scan' as const } : null
  }
  const pin = typeof input.pin === 'string' ? input.pin.trim() : ''
  return pinPattern.test(pin) ? { token: pin, orderId: null, method: 'pin_entry' as const } : null
}

async function verifyCredential(input: ClaimInput, expectedOrderId?: string) {
  const parsed = credential(input)
  if (!parsed || (expectedOrderId !== undefined && !uuidPattern.test(expectedOrderId))) return null
  if (expectedOrderId !== undefined && parsed.orderId !== null && parsed.orderId !== expectedOrderId) return null
  const { supabase } = await requireBranchAdmin()
  const result = await supabase.rpc('match_branch_admin_claim_credential', {
    p_token: parsed.token,
    p_order_id: expectedOrderId ?? parsed.orderId,
  })
  if (result.error) return { supabase, parsed, match: null, reason: 'unavailable' as const }
  const match = parseMatchedOrder(result.data)
  const reason = isRecord(result.data) && result.data.reason === 'ambiguous' ? 'ambiguous' as const : null
  return { supabase, parsed, match, reason }
}

export async function matchClaimOrderAction(input: ClaimInput): Promise<ClaimActionResult> {
  const verified = await verifyCredential(input)
  if (verified?.match) return { ok: true, order: verified.match }
  return {
    ok: false,
    error: verified?.reason === 'unavailable' ? 'Claim verification is temporarily unavailable. Please retry; the credential has not been rejected.' : verified?.reason === 'ambiguous'
      ? 'More than one Ready order uses this PIN. Scan the customer QR code instead.'
      : 'Claim verification failed. Check the customer’s claim credential.',
  }
}

export async function verifyAndReleaseOrderAction(input: ClaimInput, expectedOrderId: string): Promise<ReleaseActionResult> {
  const verified = await verifyCredential(input, expectedOrderId)
  if (!verified?.match) return { ok: false, error: verified?.reason === 'unavailable' ? 'Claim verification is temporarily unavailable. Please retry before releasing this order.' : 'Claim verification failed. Check the customer’s claim credential.' }

  const rpcNames: Record<ServiceCode, string> = {
    bw_print: 'release_bw_print_order', colored_print: 'release_colored_print_order',
    book_binding: 'release_book_binding_order', photo_print: 'release_photo_print_order',
    tarpaulin_printing: 'release_tarpaulin_order',
  }
  const release = await verified.supabase.rpc(rpcNames[verified.match.serviceCode], {
    p_order_id: verified.match.id,
    p_token: verified.parsed.token,
    p_verification_method: verified.parsed.method,
  })
  if (release.error?.code === '28000' || release.error?.code === '22023') {
    return { ok: false, error: 'Claim verification failed. Check the customer’s claim credential.' }
  }
  if (release.error?.code === '23514') {
    return { ok: false, error: 'This order cannot be released because required stock is insufficient.', inventoryHelp: true }
  }
  if (release.error?.code === '55000') {
    return { ok: false, error: 'This order could not be released. Refresh and check its release requirements before trying again.' }
  }
  if (release.error) return { ok: false, error: 'Release could not be confirmed. Refresh the order and release log before trying again.' }

  revalidatePath('/staff/order-verification')
  revalidatePath('/staff/release-records')
  revalidatePath('/staff/orders')
  revalidatePath('/staff/standard-operations')
  revalidatePath('/staff/tarpaulin')
  return { ok: true, orderReference: verified.match.orderReference }
}
