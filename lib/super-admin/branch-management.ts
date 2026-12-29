import 'server-only'
import { cache } from 'react'

import { requireSuperAdmin } from '../auth/super-admin'

export type BranchManagement = {
  display_name: string
  counts: { total: number; active: number; inactive: number }
  branches: Array<{
    id: string
    name: string
    address: string
    is_active: boolean
    created_at: string
    branch_admin: { profile_id: string; full_name: string } | null
  }>
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const timestampPattern = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/
const record = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
const nonemptyText = (value: unknown): value is string => typeof value === 'string' && value.trim().length > 0
const count = (value: unknown): value is number => Number.isSafeInteger(value) && (value as number) >= 0

function isBranchManagement(value: unknown): value is BranchManagement {
  if (!record(value) || !nonemptyText(value.display_name) || !record(value.counts) ||
      !count(value.counts.total) || !count(value.counts.active) || !count(value.counts.inactive) ||
      !Array.isArray(value.branches)) return false
  if (value.counts.total !== value.branches.length ||
      value.counts.total !== value.counts.active + value.counts.inactive) return false

  let active = 0
  for (const branch of value.branches) {
    if (!record(branch) || typeof branch.id !== 'string' || !uuidPattern.test(branch.id) ||
        !nonemptyText(branch.name) || !nonemptyText(branch.address) ||
        typeof branch.is_active !== 'boolean' ||
        !nonemptyText(branch.created_at) || !timestampPattern.test(branch.created_at) ||
        Number.isNaN(Date.parse(branch.created_at))) return false
    if (branch.is_active) active += 1
    if (branch.branch_admin !== null &&
        (!record(branch.branch_admin) || typeof branch.branch_admin.profile_id !== 'string' ||
         !uuidPattern.test(branch.branch_admin.profile_id) || !nonemptyText(branch.branch_admin.full_name))) return false
  }
  return active === value.counts.active
}

export function getBranchManagement(expectedProfile: string): Promise<BranchManagement | null>
export function getBranchManagement(): Promise<BranchManagement>
export async function getBranchManagement(expectedProfile?: string) {
  const { supabase, profileId } = await requireSuperAdmin()
  if (expectedProfile !== undefined && expectedProfile !== profileId) return null
  const { data, error } = await supabase.rpc('get_super_admin_branch_management')
  if (error) {
    throw new Error('Unable to load branch management.')
  }
  if (!isBranchManagement(data)) {
    throw new Error('Invalid branch management response.')
  }
  return data
}

// Share the layout's read with the page. Actions use the uncached function
// above so a reconciliation after a write always sees the latest assignment.
export const getBranchManagementForRender = cache(getBranchManagement)
