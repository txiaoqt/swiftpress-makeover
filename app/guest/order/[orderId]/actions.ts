'use server'

import { redirect } from 'next/navigation'
import { readGuestCredentials } from '../../../../lib/auth/guest-session'
import { createAdminClient } from '../../../../lib/supabase/admin'

type Value = Record<string, unknown>
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const record = (value: unknown): value is Value => typeof value === 'object' && value !== null && !Array.isArray(value)

export type GuestTracking = {
  orderId: string
  orderReference: string
  serviceName: string
  branchName: string
  branchAddress: string
  status: 'pending' | 'confirmed' | 'processing' | 'ready_for_claiming' | 'completed'
  quantity: number
  totalAmount: number
  createdAt: string | null
  confirmedAt: string | null
  processingStartedAt: string | null
  readyAt: string | null
  completedAt: string | null
  estimate: { status: string; earliestReadyAt: string | null; latestReadyAt: string | null; unavailableReason: string | null } | null
  history: Array<{ fromStatus: string | null; toStatus: string; reason: string | null; changedAt: string }>
}

export type GuestClaimCredential = { orderId: string; orderReference: string; token: string }

const textOrNull = (value: unknown) => typeof value === 'string' ? value : null

function parseTracking(value: unknown, expectedOrderId: string): GuestTracking | null {
  if (!record(value) || value.order_id !== expectedOrderId || !uuid.test(String(value.order_id)) || typeof value.order_reference !== 'string' || typeof value.service_display_name !== 'string' || !record(value.branch)) return null
  const status = String(value.status)
  if (!['pending', 'confirmed', 'processing', 'ready_for_claiming', 'completed'].includes(status)) return null
  const quantity = Number(value.quantity)
  const totalAmount = Number(value.total_amount)
  if (!Number.isInteger(quantity) || quantity < 1 || !Number.isFinite(totalAmount) || totalAmount <= 0 || typeof value.branch.name !== 'string' || typeof value.branch.address !== 'string') return null
  const estimate = record(value.estimate) ? { status: String(value.estimate.status), earliestReadyAt: textOrNull(value.estimate.earliest_ready_at), latestReadyAt: textOrNull(value.estimate.latest_ready_at), unavailableReason: textOrNull(value.estimate.unavailable_reason) } : null
  const history = Array.isArray(value.history) ? value.history.flatMap((item) => record(item) && typeof item.to_status === 'string' && typeof item.changed_at === 'string' ? [{ fromStatus: textOrNull(item.from_status), toStatus: item.to_status, reason: textOrNull(item.reason), changedAt: item.changed_at }] : []) : []
  return { orderId: String(value.order_id), orderReference: value.order_reference, serviceName: value.service_display_name, branchName: value.branch.name, branchAddress: value.branch.address, status: status as GuestTracking['status'], quantity, totalAmount, createdAt: textOrNull(value.created_at), confirmedAt: textOrNull(value.confirmed_at), processingStartedAt: textOrNull(value.processing_started_at), readyAt: textOrNull(value.ready_at), completedAt: textOrNull(value.completed_at), estimate, history }
}

export async function readGuestOrderTracking(orderId: string) {
  if (!uuid.test(orderId)) return null
  const credentials = await readGuestCredentials()
  if (!credentials) redirect('/guest/session-ended')
  const { data, error } = await createAdminClient().rpc('get_guest_order_tracking', { p_session_id: credentials.sessionId, p_access_token: credentials.token, p_order_id: orderId })
  if (error?.code === '28000') redirect('/guest/session-ended')
  return error ? null : parseTracking(data, orderId)
}

export async function readGuestClaimCredential(orderId: string): Promise<GuestClaimCredential | null> {
  if (!uuid.test(orderId)) return null
  const credentials = await readGuestCredentials()
  if (!credentials) redirect('/guest/session-ended')
  const { data, error } = await createAdminClient().rpc('get_guest_claim_credential', { p_session_id: credentials.sessionId, p_access_token: credentials.token, p_order_id: orderId })
  if (error?.code === '28000') redirect('/guest/session-ended')
  if (error || !record(data) || data.order_id !== orderId || typeof data.order_reference !== 'string' || typeof data.token !== 'string' || !/^[0-9]{6,8}$/.test(data.token)) return null
  return { orderId, orderReference: data.order_reference, token: data.token }
}
