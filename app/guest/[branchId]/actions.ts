'use server'

import { revalidatePath } from 'next/cache'
import { redirect } from 'next/navigation'

import {
  getGuestSession,
  setGuestCredentials,
} from '../../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../../lib/guest/anchored-order-recovery'
import { createAdminClient } from '../../../lib/supabase/admin'

export type StartGuestActionState = { status: 'idle' | 'error'; message: string }

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export async function startGuestSessionAction(
  branchId: string,
  _state: StartGuestActionState,
): Promise<StartGuestActionState> {
  void _state
  if (!uuidPattern.test(branchId)) {
    return { status: 'error', message: 'This branch QR code is invalid.' }
  }

  const existing = await getGuestSession()
  if (existing) {
    if (existing.branchId !== branchId) {
      return {
        status: 'error',
        message: 'Your current Guest session belongs to another branch. Finish or let that session expire before scanning a different branch QR.',
      }
    }
    if (existing.status === 'anchored') {
      const recovery = await recoverAnchoredGuestOrder(existing)
      if (recovery) redirect(`/guest/order/${recovery.orderId}`)
      redirect('/guest/session-ended')
    }
    redirect('/guest/order/new')
  }

  const { data, error } = await createAdminClient().rpc('create_guest_session', {
    p_branch_id: branchId,
  })
  const row = Array.isArray(data) ? data[0] : null

  if (
    error || !row || typeof row.session_id !== 'string' ||
    typeof row.access_token !== 'string'
  ) {
    return {
      status: 'error',
      message: error?.code === '22023'
        ? 'This SwiftPress branch is unavailable.'
        : error?.code === '55000' && error.message === 'SwiftPress Guest ordering is unavailable outside branch operating hours'
          ? 'Guest ordering is currently unavailable because this branch is closed. Please try again during operating hours.'
          : 'SwiftPress could not start a secure Guest session. Please try again.',
    }
  }

  await setGuestCredentials(row.session_id, row.access_token)
  revalidatePath('/guest', 'layout')
  redirect('/guest/order/new')
}
