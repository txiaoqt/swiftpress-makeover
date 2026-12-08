import 'server-only'

import { requireBranchAdmin } from '../auth/branch-admin'

export const manualServices = ['bw_print', 'colored_print', 'book_binding', 'photo_print'] as const
export type ManualService = (typeof manualServices)[number]
export type ManualDraftStatus = 'draft' | 'processing' | 'ready_for_review' | 'payment_pending' | 'converted' | 'expired'
export type ManualDraft = {
  id: string
  serviceCode: ManualService
  status: ManualDraftStatus
  createdAt: string
  initiatingStaffName?: string | null
  initiatingBranchAdminId: string
  configurationLockedAt: string | null
}
export type ManualDraftCursor = { createdAt: string; id: string }
export type ManualDraftWorkspace = { available: boolean; drafts: ManualDraft[]; nextCursor: ManualDraftCursor | null }

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const statuses: ManualDraftStatus[] = ['draft', 'processing', 'ready_for_review', 'payment_pending', 'converted', 'expired']
const missingRpc = (code: string | undefined) => code === 'PGRST202' || code === '42883'

export function isManualService(value: unknown): value is ManualService {
  return typeof value === 'string' && manualServices.some(service => service === value)
}

export function isManualDraftId(value: unknown): value is string {
  return typeof value === 'string' && uuid.test(value)
}

function isTimestamp(value: unknown): value is string {
  return typeof value === 'string' && /T.*(?:Z|[+-]\d\d:\d\d)$/.test(value) && Number.isFinite(Date.parse(value))
}

export function parseManualDraftCursor(createdAt: unknown, id: unknown): ManualDraftCursor | null {
  if (createdAt == null && id == null) return null
  if (!isTimestamp(createdAt) || !isManualDraftId(id)) throw new Error('Invalid Manual draft cursor.')
  return { createdAt, id }
}

function parseDraft(value: unknown): ManualDraft {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Invalid Manual draft contract.')
  const row = value as Record<string, unknown>
  if (Object.keys(row).filter(key => key !== 'initiating_staff_name').sort().join(',') !== 'configuration_locked_at,created_at,id,initiating_branch_admin_id,service_code,status' || (row.initiating_staff_name != null && (typeof row.initiating_staff_name !== 'string' || !row.initiating_staff_name.trim())) ||
    !isManualDraftId(row.id) || !isManualService(row.service_code) ||
    !statuses.includes(row.status as ManualDraftStatus) || !isTimestamp(row.created_at) ||
    !isManualDraftId(row.initiating_branch_admin_id) ||
    (row.configuration_locked_at !== null && !isTimestamp(row.configuration_locked_at))) {
    throw new Error('Invalid Manual draft contract.')
  }
  return { id: row.id, serviceCode: row.service_code, status: row.status as ManualDraftStatus,
    createdAt: row.created_at, initiatingStaffName: typeof row.initiating_staff_name === 'string' ? row.initiating_staff_name : null, initiatingBranchAdminId: row.initiating_branch_admin_id,
    configurationLockedAt: row.configuration_locked_at as string | null }
}

/** Only a missing protected contract is an unavailable development capability. */
export async function getManualDraftWorkspace(cursor: ManualDraftCursor | null = null): Promise<ManualDraftWorkspace> {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('list_active_manual_order_submissions', {
    p_before_created_at: cursor?.createdAt ?? null,
    p_before_id: cursor?.id ?? null,
  })
  if (error) {
    if (missingRpc(error.code)) return { available: false, drafts: [], nextCursor: null }
    throw new Error('SwiftPress could not load Manual drafts.')
  }
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('Invalid Manual draft list contract.')
  const response = data as Record<string, unknown>
  if (Object.keys(response).sort().join(',') !== 'items,next_cursor' ||
    !Array.isArray(response.items) || response.items.length > 50) throw new Error('Invalid Manual draft list contract.')
  const drafts = response.items.map(parseDraft)
  if (new Set(drafts.map(draft=>draft.id)).size!==drafts.length) throw new Error('Duplicate Manual draft identity.')
  if (drafts.some(draft => draft.status === 'converted' || draft.status === 'expired')) throw new Error('Invalid active Manual draft list.')
  let nextCursor: ManualDraftCursor | null = null
  if (response.next_cursor !== null) {
    if (!response.next_cursor || typeof response.next_cursor !== 'object' || Array.isArray(response.next_cursor)) throw new Error('Invalid Manual draft cursor.')
    const raw = response.next_cursor as Record<string, unknown>
    if (Object.keys(raw).sort().join(',') !== 'created_at,id') throw new Error('Invalid Manual draft cursor.')
    nextCursor = parseManualDraftCursor(raw.created_at, raw.id)
    if (!nextCursor || drafts.length !== 50 || nextCursor.id !== drafts[49].id || nextCursor.createdAt !== drafts[49].createdAt) {
      throw new Error('Invalid Manual draft cursor.')
    }
  }
  return { available: true, drafts, nextCursor }
}

export async function getManualDraft(id: string): Promise<{ available: boolean; draft: ManualDraft | null }> {
  if (!isManualDraftId(id)) throw new Error('Invalid Manual draft identity.')
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_manual_order_submission', { p_submission_id: id })
  if (error) {
    if (missingRpc(error.code)) return { available: false, draft: null }
    throw new Error('SwiftPress could not load the Manual draft.')
  }
  if (data === null) return { available: true, draft: null }
  const draft = parseDraft(data)
  if (draft.id !== id) throw new Error('Manual draft identity mismatch.')
  return { available: true, draft }
}

export async function createManualDraft(serviceCode: unknown, requestId: unknown): Promise<ManualDraft> {
  if (!isManualService(serviceCode) || !isManualDraftId(requestId)) throw new Error('Invalid Manual draft request.')
  const { supabase } = await requireBranchAdmin()
  // A created draft must remain recoverable after an uncertain response.
  const readiness = await getManualDraftWorkspace()
  if (!readiness.available) throw new Error('Manual draft creation is unavailable.')
  const { data, error } = await supabase.rpc('create_manual_order_submission', {
    p_service_code: serviceCode,
    p_creation_request_id: requestId,
  })
  if (error) {
    if (error.code === 'PT409') {
      switch (error.message) {
        case 'Manual ordering is unavailable outside branch operating hours':
          throw new Error('Manual orders can only be created during branch operating hours.')
        case 'Manual service is unavailable':
          throw new Error('This service is currently unavailable for walk-in orders.')
        case 'Creation request identity was reused with different meaning':
          throw new Error('This request conflicts with an existing draft. Review active drafts.')
        case 'Manual creation result is unavailable; reconcile the same request identity':
          throw new Error('Creation could not be confirmed. Retry or review active drafts.')
        default:
          throw new Error('Manual order is currently unavailable. Refresh and review active drafts.')
      }
    }
    throw new Error('Manual creation result is uncertain. Retry with the same request identity or review active drafts.')
  }
  if (!isManualDraftId(data)) throw new Error('Manual creation result is uncertain. Retry with the same request identity or review active drafts.')
  const result = await getManualDraft(data)
  if (!result.available || !result.draft || result.draft.serviceCode !== serviceCode) {
    throw new Error('Manual creation result is uncertain. Retry with the same request identity or review active drafts.')
  }
  return result.draft
}
