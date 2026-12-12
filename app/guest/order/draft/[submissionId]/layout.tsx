import { GuestLayoutExit } from '../../../../../components/order/guest-layout-exit'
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
    endpoint="/guest/api/order/draft-participation">{children}<GuestLayoutExit><div id="guest-draft-cancel" className="mx-auto max-w-[540px] px-4 pb-8"><ActiveOrderExit submissionId={submissionId} kind="cancel" label="Cancel order" destination="/guest/session-ended" cancelAction={cancelGuestActiveOrderAction} className="min-h-12 w-full rounded-xl border border-slate-300 bg-white px-5 py-3 text-sm font-semibold text-slate-700 hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-600" /></div></GuestLayoutExit></RegisteredDraftParticipation>
}
