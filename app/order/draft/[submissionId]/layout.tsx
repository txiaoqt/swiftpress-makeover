import type { ReactNode } from 'react'
import { RegisteredDraftParticipation } from '../../../../components/order/registered-draft-participation'
import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { canContinueRegisteredDraft } from '../../../../lib/files/draft-retention-state'

export default async function DraftLayout({ children, params }: {
  children: ReactNode; params: Promise<{ submissionId: string }>
}) {
  const { submissionId } = await params
  const { supabase } = await requireRegisteredCustomer()
  const retention = await supabase.rpc('get_registered_draft_retention_state', {
    p_submission_id: submissionId,
  }).abortSignal(AbortSignal.timeout(5_000))
  if (!canContinueRegisteredDraft(retention)) {
    throw new Error('This order setup is no longer available. Start a new order when ready.')
  }
  if (process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true' &&
    process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED !== 'true') {
    throw new Error('Secure ordering is temporarily unavailable. Please try again later.')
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
