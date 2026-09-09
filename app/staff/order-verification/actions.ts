'use server'

import { revalidatePath } from 'next/cache'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const pinPattern = /^[0-9]{6,8}$/
const supportedServices = ['bw_print', 'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing'] as const
type ServiceCode = typeof supportedServices[number]

export type ClaimMode = 'qr' | 'pin'
export type ClaimInput = { mode: 'qr'; qrPayload: string } | { mode: 'pin'; orderReference: string; pin: string }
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
  | { ok: false; error: string }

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

function parsePinInput(input: ClaimInput) {
  if (input.mode !== 'pin') return null
  const orderReference = typeof input.orderReference === 'string' ? input.orderReference.normalize('NFKC').trim() : ''
  const pin = typeof input.pin === 'string' ? input.pin.trim() : ''
  if (!orderReference || orderReference.length > 100 || !pinPattern.test(pin)) return null
  return { orderReference, pin }
}

async function resolveById(supabase: Awaited<ReturnType<typeof requireBranchAdmin>>['supabase'], orderId: string) {
  const { data, error } = await supabase.rpc('get_branch_admin_order_detail', { p_order_id: orderId })
  return error ? null : parseMatchedOrder(data)
}

async function resolveByReference(supabase: Awaited<ReturnType<typeof requireBranchAdmin>>['supabase'], orderReference: string) {
  const result = await supabase.rpc('get_branch_admin_orders', {
    p_status: 'ready_for_claiming', p_service: null, p_order_type: null, p_search: orderReference, p_page: 1,
  })
  if (result.error || !isRecord(result.data) || !Array.isArray(result.data.items)) return null
  const exact = result.data.items.filter((item) => isRecord(item) && item.order_reference === orderReference)
  if (exact.length !== 1 || typeof exact[0].id !== 'string' || !uuidPattern.test(exact[0].id)) return null
  return resolveById(supabase, exact[0].id)
}

function parseMatchedOrder(value: unknown): MatchedClaimOrder | null {
  if (!isRecord(value) || typeof value.id !== 'string' || !uuidPattern.test(value.id) ||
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

async function resolveInput(input: ClaimInput) {
  const { supabase } = await requireBranchAdmin()
  if (!isRecord(input) || (input.mode !== 'qr' && input.mode !== 'pin')) return { supabase, match: null, token: null, method: null }
  if (input.mode === 'qr') {
    const qr = parseQrPayload(input.qrPayload)
    return qr ? { supabase, match: await resolveById(supabase, qr.orderId), token: qr.token, method: 'qr_scan' as const } : { supabase, match: null, token: null, method: null }
  }
  const pin = parsePinInput(input)
  return pin ? { supabase, match: await resolveByReference(supabase, pin.orderReference), token: pin.pin, method: 'pin_entry' as const } : { supabase, match: null, token: null, method: null }
}

export async function matchClaimOrderAction(input: ClaimInput): Promise<ClaimActionResult> {
  const { match } = await resolveInput(input)
  return match
    ? { ok: true, order: match }
    : { ok: false, error: 'No eligible Ready for Claiming order matched the supplied information.' }
}

export async function verifyAndReleaseOrderAction(input: ClaimInput): Promise<ReleaseActionResult> {
  const { supabase, match, token, method } = await resolveInput(input)
  if (!match || !token || !method) return { ok: false, error: 'Verification failed. Check the claim information and try again.' }

  const throttle = await supabase.rpc('throttle_branch_admin_claim_verification')
  if (throttle.error) return { ok: false, error: 'Verification is temporarily unavailable. Please wait and try again.' }

  const rpcNames: Record<ServiceCode, string> = {
    bw_print: 'release_bw_print_order', colored_print: 'release_colored_print_order',
    book_binding: 'release_book_binding_order', photo_print: 'release_photo_print_order',
    tarpaulin_printing: 'release_tarpaulin_order',
  }
  const release = await supabase.rpc(rpcNames[match.serviceCode], {
    p_order_id: match.id, p_token: token, p_verification_method: method,
  })
  if (release.error) return { ok: false, error: 'Verification failed. Check the claim information and try again.' }

  revalidatePath('/staff/order-verification')
  revalidatePath('/staff/release-records')
  revalidatePath('/staff/orders')
  revalidatePath('/staff/standard-operations')
  revalidatePath('/staff/tarpaulin')
  return { ok: true, orderReference: match.orderReference }
}
