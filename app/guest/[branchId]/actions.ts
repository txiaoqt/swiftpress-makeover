'use server'

import { revalidatePath } from '@/web/invalidation'
import { redirect } from '@/web/nav'

import {
  getGuestSession,
  setGuestCredentials,
} from '../../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../../lib/guest/anchored-order-recovery'
import { createAdminClient } from '../../../lib/supabase/admin'

export type StartGuestActionState = { status: 'idle' | 'error'; message: string }

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const unavailableMessage = 'Unable to start a Walk-in session right now. Please try again later.'

export async function startGuestSessionAction(
  branchId: string,
  _state: StartGuestActionState,
): Promise<StartGuestActionState> {
  void _state
  if (!uuidPattern.test(branchId)) {
    return { status: 'error', message: 'This branch QR code is invalid.' }
  }

  let existing
  try {
    existing = await getGuestSession()
  } catch {
    return { status: 'error', message: unavailableMessage }
  }
  if (existing) {
    if (existing.branchId !== branchId) {
      return {
        status: 'error',
        message: 'Your current Walk-in session belongs to another branch. Finish or let that session expire before scanning a different branch QR.',
      }
    }
    if (existing.status === 'anchored') {
      const recovery = await recoverAnchoredGuestOrder(existing)
      if (recovery) redirect(`/guest/order/${recovery.orderId}`)
      redirect('/guest/session-ended')
    }
    redirect('/guest/order/new')
  }

  let response
  try {
    response = await createAdminClient().rpc('create_guest_session', {
      p_branch_id: branchId,
    })
  } catch {
    return { status: 'error', message: unavailableMessage }
  }
  const { data, error } = response
  const row = Array.isArray(data) && data.length === 1 ? data[0] : null

  if (
    error || !row || typeof row !== 'object' ||
    typeof row.session_id !== 'string' || !uuidPattern.test(row.session_id) ||
    typeof row.access_token !== 'string' || !/^[0-9a-f]{64}$/.test(row.access_token)
  ) {
    return {
      status: 'error',
      message: error?.code === '22023'
        ? 'This SwiftPress branch is unavailable.'
        : error?.code === '55000' && error.message === 'SwiftPress Guest ordering is unavailable outside branch operating hours'
          ? 'Walk-in session unavailable. Please come back during store operating hours.'
          : error?.code === '28000'
            ? 'Your Walk-in session has expired. Scan the branch QR code again to start a new Walk-in session.'
            : unavailableMessage,
    }
  }

  await setGuestCredentials(row.session_id, row.access_token)
  revalidatePath('/guest', 'layout')
  redirect('/guest/order/new')
}
