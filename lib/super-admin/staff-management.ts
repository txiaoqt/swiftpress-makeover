import 'server-only'

import { requireSuperAdmin } from '../auth/super-admin'
import { createAdminClient } from '../supabase/admin'
import { isTemporaryDependencyFailure } from '../backend/rpc-failure'

export type StaffManagement = {
  display_name: string
  counts: { total: number; active: number; inactive: number; pending?: number }
  branches: Array<{ id: string; name: string; address: string; is_active: boolean; current_branch_admin_profile_id: string | null }>
  staff: Array<{ profile_id: string; full_name: string; branch_id: string; branch_name: string; branch_is_active: boolean; is_active: boolean; operational_status?: 'active' | 'inactive' | 'pending_invitation' | 'pending_setup' | 'unverified'; onboarding_record?: Record<string, unknown> | null; onboarding_classification?: 'pending_invitation' | 'pending_setup' | 'completed' | 'legacy_confirmed' | 'legacy_unresolved'; created_at: string; updated_at: string; email: string | null }>
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const timestamp = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/
const object = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)
const text = (v: unknown): v is string => typeof v === 'string' && v.trim().length > 0
const validUuid = (v: unknown): v is string => typeof v === 'string' && uuid.test(v)
const validTime = (v: unknown): v is string => typeof v === 'string' && timestamp.test(v) && !Number.isNaN(Date.parse(v))
const count = (v: unknown): v is number => Number.isSafeInteger(v) && (v as number) >= 0

type Projection = Omit<StaffManagement, 'staff'> & { staff: Array<Omit<StaffManagement['staff'][number], 'email'>> }

function parse(value: unknown): Projection {
  if (!object(value) || !text(value.display_name) || !object(value.counts) ||
      !count(value.counts.total) || !count(value.counts.active) || !count(value.counts.inactive) ||
      !Array.isArray(value.branches) || !Array.isArray(value.staff)) throw new Error('Invalid staff management response.')
  const currentContract = value.contract_version !== undefined
  if (currentContract && (value.contract_version !== 2 || !count(value.counts.pending))) throw new Error('Invalid staff management response.')
  const branches = new Map<string, Projection['branches'][number]>()
  for (const row of value.branches) {
    if (!object(row) || !validUuid(row.id) || branches.has(row.id) || !text(row.name) ||
        !text(row.address) || typeof row.is_active !== 'boolean' ||
        !(row.current_branch_admin_profile_id === null || validUuid(row.current_branch_admin_profile_id))) {
      throw new Error('Invalid staff management response.')
    }
    branches.set(row.id, row as Projection['branches'][number])
  }
  const staff = new Map<string, Projection['staff'][number]>()
  for (const row of value.staff) {
    if (object(row) && (row.onboarding_classification !== undefined || row.onboarding_record !== undefined)) {
      if (!['pending_invitation', 'pending_setup', 'completed', 'legacy_confirmed', 'legacy_unresolved'].includes(String(row.onboarding_classification)) ||
          !(row.onboarding_record === null || object(row.onboarding_record)) ||
          (['pending_invitation', 'pending_setup'].includes(String(row.onboarding_classification)) && row.operational_status !== row.onboarding_classification)) throw new Error('Invalid onboarding projection.')
      const record = row.onboarding_record
      const assignment = object(record) && record.current
      if (object(assignment) && Object.keys(assignment).length && assignment.profile_id !== row.profile_id) throw new Error('Invalid onboarding assignment.')
      if (row.onboarding_classification === 'completed' && (!object(assignment) ||
          !['accepted_at', 'setup_at', 'signed_out_at', 'normal_session_id', 'completed_at'].every(key => text(assignment[key])))) throw new Error('Invalid completed onboarding.')
      if (row.onboarding_classification === 'legacy_confirmed' && (!object(record) || !object(record.legacy_confirmation) ||
          record.legacy_confirmation.profile_id !== row.profile_id || !validUuid(record.legacy_confirmation.actor) ||
          !validTime(record.legacy_confirmation.confirmed_at) || !text(record.legacy_confirmation.evidence))) throw new Error('Invalid legacy attestation.')
    }
    if (!object(row) || !validUuid(row.profile_id) || staff.has(row.profile_id) ||
        !text(row.full_name) || !validUuid(row.branch_id) || !text(row.branch_name) ||
        typeof row.branch_is_active !== 'boolean' || typeof row.is_active !== 'boolean' ||
        !validTime(row.created_at) || !validTime(row.updated_at)) throw new Error('Invalid staff management response.')
    if (!currentContract && row.operational_status !== undefined) throw new Error('Invalid staff management response.')
    if (currentContract && (!['active', 'inactive', 'pending_invitation', 'pending_setup', 'unverified'].includes(String(row.operational_status)) ||
        (row.operational_status === 'active' && (!row.is_active || !row.branch_is_active)) ||
        (['pending_invitation', 'pending_setup'].includes(String(row.operational_status)) && !row.is_active))) throw new Error('Invalid staff management response.')
    const branch = branches.get(row.branch_id)
    if (!branch || branch.name !== row.branch_name || branch.is_active !== row.branch_is_active) throw new Error('Invalid staff management response.')
    staff.set(row.profile_id, row as Projection['staff'][number])
  }
  if (value.counts.total !== staff.size ||
      value.counts.active !== [...staff.values()].filter(s => currentContract ? s.operational_status === 'active' : s.is_active).length ||
      value.counts.inactive !== [...staff.values()].filter(s => currentContract ? s.operational_status === 'inactive' : !s.is_active).length ||
      value.counts.total !== value.counts.active + value.counts.inactive + (currentContract ? value.counts.pending as number : 0)) throw new Error('Invalid staff management response.')
  if (currentContract && (value.counts.pending !== [...staff.values()].filter(s => ['pending_invitation', 'pending_setup', 'unverified'].includes(s.operational_status ?? '')).length ||
      new Set([...staff.values()].map(s => s.branch_id)).size !== staff.size)) throw new Error('Invalid staff management response.')
  for (const branch of branches.values()) {
    const active = [...staff.values()].filter(s => s.branch_id === branch.id && s.is_active)
    if (active.length > 1 || (active[0]?.profile_id ?? null) !== branch.current_branch_admin_profile_id ||
        (branch.is_active && active.length !== 1)) throw new Error('Invalid staff management response.')
  }
  return value as Projection
}

export function getStaffManagement(): Promise<StaffManagement>
export function getStaffManagement(expectedProfile: string): Promise<StaffManagement | null>
export async function getStaffManagement(expectedProfile?: string) {
  const { supabase, profileId } = await requireSuperAdmin()
  if (expectedProfile !== undefined && expectedProfile !== profileId) return null
  const { data, error } = await supabase.rpc('get_super_admin_staff_management')
  if (error) throw new Error('Unable to load staff management.')
  const parsed = parse(data)
  // A baseline response cannot establish invitation completion. Keep it readable
  // during application-first rollout without asserting operational Active status.
  const legacy = parsed.staff.some(row => row.operational_status === undefined)
  const projection: Projection = legacy ? { ...parsed,
    staff: parsed.staff.map(row => ({ ...row, operational_status: row.is_active ? 'unverified' : 'inactive' })),
    counts: { total: parsed.staff.length, active: 0, inactive: parsed.staff.filter(row => !row.is_active).length,
      pending: parsed.staff.filter(row => row.is_active).length },
  } : parsed
  const admin = createAdminClient()
  const staff: StaffManagement['staff'] = []
  // Bound provider fan-out. An unavailable email is never an invented identity
  // and cannot authorize recovery; the protected profile/branch projection stays readable.
  for (let offset = 0; offset < projection.staff.length; offset += 4) {
    staff.push(...await Promise.all(projection.staff.slice(offset, offset + 4).map(async row => {
      let response
      try { response = await admin.auth.admin.getUserById(row.profile_id) }
      catch (error) {
        if (isTemporaryDependencyFailure(error)) return { ...row, email: null }
        throw new Error('Unable to verify staff identity.', { cause: error })
      }
      const { data: identity, error: authError } = response
      if (authError) {
        if (isTemporaryDependencyFailure(authError)) return { ...row, email: null }
        throw new Error('Unable to verify staff identity.', { cause: authError })
      }
      const email = identity.user?.email?.trim().toLowerCase()
      if (identity.user?.id !== row.profile_id || !email ||
          !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new Error('Unable to verify staff identity.')
      return { ...row, email }
    })))
  }
  return { ...projection, staff }
}
