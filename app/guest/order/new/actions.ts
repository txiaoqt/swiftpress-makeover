'use server'

import { redirect } from 'next/navigation'

import { getGuestSession } from '../../../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../../../lib/guest/anchored-order-recovery'
import { createAdminClient } from '../../../../lib/supabase/admin'

export type GuestServiceActionState = { status: 'idle' | 'error'; message: string }
const serviceCodePattern = /^[a-z0-9_]+$/
const guestServiceCodes = new Set([
  'bw_print',
  'colored_print',
  'book_binding',
  'photo_print',
])

export async function createGuestDraftAction(
  _state: GuestServiceActionState,
  formData: FormData,
): Promise<GuestServiceActionState> {
  const values = formData.getAll('serviceCode')
  const serviceCode = values.length === 1 && typeof values[0] === 'string' ? values[0] : ''
  if (!serviceCodePattern.test(serviceCode) || !guestServiceCodes.has(serviceCode)) {
    return { status: 'error', message: 'Select an available SwiftPress service.' }
  }

  const session = await getGuestSession()
  if (!session) redirect('/guest/session-ended')
  if (session.status === 'anchored') {
    const recovery = await recoverAnchoredGuestOrder(session)
    if (recovery) redirect(`/guest/order/${recovery.orderId}`)
    redirect('/guest/session-ended')
  }

  const { data, error } = await createAdminClient().rpc('create_guest_submission', {
    p_session_id: session.sessionId,
    p_access_token: session.token,
    p_service_code: serviceCode,
  })

  if (error || typeof data !== 'string') {
    if (error?.code === '28000') redirect('/guest/session-ended')
    return {
      status: 'error',
      message: error?.code === '55000'
        ? 'That service is not available for Guest ordering.'
        : 'SwiftPress could not start your order. Please try again.',
    }
  }

  redirect(`/guest/order/draft/${data}`)
}
