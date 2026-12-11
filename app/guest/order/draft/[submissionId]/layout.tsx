import { openOrderSessionWithContentionRecovery } from '../../../../../lib/order/open-order-session'
import { ActiveOrderExit } from '../../../../../components/order/active-order-exit'
import { cancelGuestActiveOrderAction } from './cancel-actions'
import type { ReactNode } from 'react'
import { redirect } from 'next/navigation'
import { getGuestSession } from '../../../../../lib/auth/guest-session'
import { createAdminClient } from '../../../../../lib/supabase/admin'
import { RegisteredDraftParticipation } from '../../../../../components/order/registered-draft-participation'

export default async function GuestDraftLayout({ children, params }: {
  children: ReactNode; params: Promise<{ submissionId: string }>
}) {
  const { submissionId } = await params
  if (!/^[0-9a-f-]{36}$/i.test(submissionId)) redirect('/guest/session-ended')
  const session = await getGuestSession()
  if (!session) return children // Existing canonical-order anchor reads retain their own authority.
  const result = await openOrderSessionWithContentionRecovery(() => createAdminClient().rpc('open_customer_order_session', {
    p_submission_id: submissionId, p_guest_session_id: session.sessionId,
  }).abortSignal(AbortSignal.timeout(5_000)))
  if (result.error) {
    if (['PGRST202', '42883'].includes(result.error.code ?? '')) return children
    throw new Error('Your ordering session could not be verified. Please retry.')
  }
  if (result.data === 'protected') return children
  if (result.data === 'closed') redirect('/guest/session-ended')
  if (result.data !== 'active') throw new Error('Your ordering session could not be verified. Please retry.')
  return <RegisteredDraftParticipation submissionId={submissionId}
    endpoint="/guest/api/order/draft-participation">{children}<div className="mx-auto max-w-5xl px-4 pb-8"><ActiveOrderExit submissionId={submissionId} kind="cancel" label="Cancel order" destination="/guest/session-ended" cancelAction={cancelGuestActiveOrderAction} className="min-h-11 rounded-lg border border-red-700 px-4 py-2 font-semibold text-red-700" /></div></RegisteredDraftParticipation>
}
