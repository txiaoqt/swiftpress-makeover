import { openOrderSessionWithContentionRecovery } from '../../../../lib/order/open-order-session'
import { redirect } from '@/web/nav'
import type { ReactNode } from 'react'
import { RegisteredDraftParticipation } from '../../../../components/order/registered-draft-participation'
import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { canContinueRegisteredDraft } from '../../../../lib/files/draft-retention-state'

export default async function DraftLayout({ children, params, initial }: {
  initial?: { id: string; session: string; retention: unknown }
  children: ReactNode; params: Promise<{ submissionId: string }>
}) {
  const { submissionId } = await params
  const { supabase } = await requireRegisteredCustomer()
  if (process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true' &&
    process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED !== 'true') {
    throw new Error('Secure ordering is temporarily unavailable. Please try again later.')
  }
  // Only an absent additive contract permits the baseline lifecycle below.
  if (initial && initial.id !== submissionId) throw new Error('Draft mismatch')
  const current = initial ? { data: initial.session, error: null }
    : await openOrderSessionWithContentionRecovery(() => supabase.rpc('open_customer_order_session', {
    p_submission_id: submissionId,
  }).abortSignal(AbortSignal.timeout(5_000)))
  if (!current.error) {
    if (current.data === 'closed') redirect('/dashboard')
    const retention = initial ? { data: initial.retention, error: null }
      : await supabase.rpc('get_registered_draft_retention_state', { p_submission_id: submissionId }).abortSignal(AbortSignal.timeout(5_000))
    if (!canContinueRegisteredDraft(retention)) throw new Error('This order setup is no longer available. Start a new order when ready.')
    if (current.data === 'protected') return children
    if (current.data !== 'active') throw new Error('This order setup is no longer available. Start a new order when ready.')
    return <RegisteredDraftParticipation submissionId={submissionId}
      endpoint="/api/order/customer-participation"
      trackWrites={process.env.SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED === 'true'}
      exclusiveWrites={process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true'}>{children}</RegisteredDraftParticipation>
  }
  if (!['PGRST202', '42883'].includes(current.error.code ?? '')) {
    throw new Error('Your ordering session could not be verified. Please retry.')
  }
  const retention = await supabase.rpc('get_registered_draft_retention_state', {
    p_submission_id: submissionId,
  }).abortSignal(AbortSignal.timeout(5_000))
  if (!canContinueRegisteredDraft(retention)) {
    throw new Error('This order setup is no longer available. Start a new order when ready.')
  }
  if (process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED !== 'true') return children
  const { data, error } = await supabase.rpc('open_registered_draft_session', {
    p_submission_id: submissionId,
  }).abortSignal(AbortSignal.timeout(5_000))
  if (error || !['active', 'protected'].includes(data)) {
    throw new Error('This order setup is no longer available. Start a new order when ready.')
  }
  if (data === 'protected') return children
  return <RegisteredDraftParticipation submissionId={submissionId}
    trackWrites={process.env.SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED === 'true'}
    exclusiveWrites={process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true'}>{children}</RegisteredDraftParticipation>
}
