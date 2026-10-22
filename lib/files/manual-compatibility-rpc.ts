import { parseManualUpload, parseManualLink, parseManualRegistration, parseCompletedManualEligibility } from './manual-compatibility'

/** Shared server adapter, not a browser API or an authorization substitute.
 * MR09 supplies an authenticated staff client, or a service-only link facade.
 * Never put the service client/key or a link token into a URL/log/retry queue. */
export type ManualRpc = (name: string, args: Record<string, unknown>) => Promise<{
  data: unknown; error: { code?: string } | null
}>
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/

async function call<T>(rpc: ManualRpc, name: string, args: Record<string, unknown>, parse: (v: unknown) => T | null) {
  let result: Awaited<ReturnType<ManualRpc>>
  try { result = await rpc(name, args) }
  catch { throw new Error('Manual file outcome is uncertain; reconcile before retrying.') }
  if (result.error) {
    if (['PGRST202', '42883'].includes(result.error.code ?? '')) return { status: 'unavailable' } as const
    throw new Error('Manual file operation could not be confirmed; reconcile before retrying.')
  }
  const value = parse(result.data)
  if (value === null) throw new Error('Invalid Manual file contract; retain the attempt.')
  return { status: 'available', value } as const
}

export function manualFileContracts(rpc: ManualRpc, submissionId: string, branchId: string) {
  if (!uuid.test(submissionId) || !uuid.test(branchId)) throw new Error('Invalid Manual scope.')
  function attempt(id: string) { if (!uuid.test(id)) throw new Error('Invalid attempt identity.'); return id }
  function link(capabilityId: string, token: string) {
    if (!uuid.test(capabilityId) || !/^[0-9a-f]{64}$/.test(token)) throw new Error('Invalid link capability.')
    return { p_capability_id: capabilityId, p_token: token }
  }
  function declaration(name: string, mime: string, size: number) {
    if (!name || name !== name.trim() || /[\/\\\u0000-\u001f]/.test(name) ||
      !/^[a-z0-9.+-]+\/[a-z0-9.+-]+$/.test(mime) || !Number.isSafeInteger(size) || size < 1) throw new Error('Invalid file declaration.')
    return { p_original_file_name: name, p_mime_type: mime, p_size_bytes: size }
  }
  const registration = (value: unknown) => parseManualRegistration(value, submissionId)
  return {
    issueDirect(name: string, mime: string, size: number) {
      return call(rpc, 'issue_manual_draft_upload', { p_submission_id: submissionId, ...declaration(name, mime, size) },
        value => parseManualUpload(value, submissionId, branchId))
    },
    issueLink(expiresAt: string) {
      if (!/T.*(?:Z|[+-]\d\d:\d\d)$/.test(expiresAt) || !Number.isFinite(Date.parse(expiresAt))) throw new Error('Explicit link expiry required.')
      return call(rpc, 'issue_manual_upload_link', { p_submission_id: submissionId, p_expires_at: expiresAt },
        value => parseManualLink(value, submissionId, branchId))
    },
    revokeLink(capabilityId: string) {
      return call(rpc, 'revoke_manual_upload_link', { p_capability_id: attempt(capabilityId) }, value => value === true ? true : null)
    },
    issueFromLink(capabilityId: string, token: string, name: string, mime: string, size: number) {
      return call(rpc, 'issue_manual_link_draft_upload', { ...link(capabilityId, token), ...declaration(name, mime, size) },
        value => parseManualUpload(value, submissionId, branchId))
    },
    register(attemptId: string) {
      return call(rpc, 'register_managed_manual_draft_file', { p_attempt_id: attempt(attemptId) }, registration)
    },
    recover() {
      return call(rpc, 'recover_managed_manual_draft_upload', { p_submission_id: submissionId },
        value => parseManualRegistration(value, submissionId, true))
    },
    registerFromLink(capabilityId: string, token: string, attemptId: string) {
      return call(rpc, 'register_managed_manual_link_file', { ...link(capabilityId, token), p_attempt_id: attempt(attemptId) }, registration)
    },
    recoverFromLink(capabilityId: string, token: string) {
      return call(rpc, 'recover_managed_manual_link_upload', link(capabilityId, token),
        value => parseManualRegistration(value, submissionId, true))
    },
    cancel(attemptId: string) {
      return call(rpc, 'cancel_managed_manual_upload', { p_attempt_id: attempt(attemptId) }, value => value === true ? true : null)
    },
    cancelFromLink(capabilityId: string, token: string, attemptId: string) {
      return call(rpc, 'cancel_managed_manual_link_upload', { ...link(capabilityId, token), p_attempt_id: attempt(attemptId) }, value => value === true ? true : null)
    },
  }
}

/** Service-only, eligibility-only reader. Does not enqueue or invoke deletion. */
export function completedManualEligibility(rpc: ManualRpc, orderId: string, fileId: string) {
  if (!uuid.test(orderId) || !uuid.test(fileId)) throw new Error('Exact Manual order/file required.')
  return call(rpc, 'get_completed_manual_file_eligibility', { p_order_id: orderId, p_file_id: fileId },
    value => value === null ? { eligible: false as const } : parseCompletedManualEligibility(value, orderId, fileId))
}
