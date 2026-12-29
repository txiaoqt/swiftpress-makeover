'use server'

import { randomUUID } from 'node:crypto'
import { revalidatePath } from '@/web/invalidation'
import { requireSuperAdmin } from '../../../../lib/auth/super-admin'
import type { TransferActionState } from '../../../../lib/inventory/transfer-actions'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const positive = /^(?:[1-9]\d{0,9})(?:\.\d{1,4})?$/
const whole = /^(?:0|[1-9]\d{0,9})$/
const precise = /^(?:0|[1-9]\d{0,9})(?:\.\d{1,4})?$/
const read = (form: FormData, key: string) => {
  const value = form.get(key)
  return typeof value === 'string' ? value.trim() : ''
}
const fail = (key: string, message: string): TransferActionState =>
  ({ key, status: 'error', message })
const missing = (code?: string) => code === 'PGRST202' || code === '42883'

export type ReturnPackageContext =
  | { state: 'unavailable' }
  | { state: 'ineligible' }
  | { state: 'available'; id: string; branchId: string; itemId: string
      baseUnit: string; packageUnit: string; capacity: number; stockBalance: number
      version: number; inTransit: number; verified: boolean }

export async function loadPhysicalPackageReturn(transferId: string): Promise<ReturnPackageContext> {
  if (!uuid.test(transferId)) throw Error('Invalid return request.')
  const { supabase } = await requireSuperAdmin()
  const response = await supabase.rpc('get_interbranch_package_return_context', { p_transfer: transferId })
  if (response.error && missing(response.error.code)) return { state: 'unavailable' }
  if (response.error) throw Error('Physical return details could not be verified.')
  const data = response.data
  if (data === null || typeof data !== 'object' || Array.isArray(data) ||
      typeof data.eligible !== 'boolean') throw Error('Invalid protected return context.')
  if (!data.eligible) return { state: 'ineligible' }
  const numeric = (value: unknown): value is number =>
    typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= 9999999999.9999
  if (data.id !== transferId || !uuid.test(String(data.branch_id)) ||
      !uuid.test(String(data.item_id)) ||
      typeof data.base_unit !== 'string' || typeof data.package_unit !== 'string' ||
      !numeric(data.configured_capacity) || data.configured_capacity <= 0 ||
      !numeric(data.source_base_balance) ||
      !Number.isSafeInteger(data.source_version) || Number(data.source_version) < 0 ||
      !numeric(data.in_transit_base) || data.in_transit_base <= 0 ||
      typeof data.source_verified !== 'boolean') throw Error('Invalid protected return details.')
  return { state: 'available', id: transferId, branchId: data.branch_id, itemId: data.item_id,
    baseUnit: data.base_unit, packageUnit: data.package_unit,
    capacity: data.configured_capacity, stockBalance: data.source_base_balance,
    version: data.source_version, inTransit: data.in_transit_base, verified: data.source_verified }
}

/** Returns inventory once, then reconciles the full source package breakdown. */
export async function settlePhysicalPackageReturn(
  state: TransferActionState, form: FormData,
): Promise<TransferActionState> {
  const key = read(form, 'operation_id')
  const transferId = read(form, 'transfer_id')
  const reconciliationId = read(form, 'reconciliation_id')
  const qtyText = read(form, 'quantity_base')
  const expectedBalance = read(form, 'expected_balance')
  const expectedVersion = read(form, 'expected_version')
  const evidence = read(form, 'evidence')
  const evidenceRef = read(form, 'evidence_reference')
  const reason = read(form, 'reason')
  const raw = read(form, 'package_groups')
  if (!uuid.test(key) || key !== state.key || !uuid.test(transferId) ||
      !uuid.test(reconciliationId) || reconciliationId === key ||
      !positive.test(qtyText) || !precise.test(expectedBalance) ||
      !/^\d{1,15}$/.test(expectedVersion) || !Number.isSafeInteger(Number(expectedVersion)) ||
      reason.length < 10 || reason.length > 200 ||
      evidenceRef.length < 3 || evidenceRef.length > 200 ||
      evidence.length < 10 || evidence.length > 2000 || raw.length > 18000 ||
      read(form, 'physical_confirmation') !== 'yes') {
    return fail(key || state.key, 'Exact return quantity, full package count, reference and evidence are required.')
  }
  let groups: unknown
  try { groups = JSON.parse(raw) } catch { return fail(key, 'Invalid physical package evidence.') }
  if (!Array.isArray(groups) || groups.length > 100 || groups.some(group => {
    if (!group || typeof group !== 'object' || Array.isArray(group)) return true
    const row = group as Record<string, unknown>
    return Object.keys(row).sort().join() !== 'capacity,count,remaining,unit,unopened' ||
      typeof row.unit !== 'string' || !/^[a-z][a-z_]{0,30}$/.test(row.unit) ||
      typeof row.unopened !== 'boolean' ||
      typeof row.count !== 'number' || !Number.isSafeInteger(row.count) ||
      row.count < 1 || row.count > 9999999999 ||
      typeof row.capacity !== 'number' || !Number.isFinite(row.capacity) || row.capacity <= 0 ||
      typeof row.remaining !== 'number' || !Number.isFinite(row.remaining) || row.remaining <= 0 ||
      row.remaining > row.capacity || row.unopened && row.remaining !== row.capacity ||
      !row.unopened && row.count !== 1
  })) return fail(key, 'Enter exact actual unopened and opened packages after the return.')
  const context = await loadPhysicalPackageReturn(transferId)
  if (context.state === 'unavailable') {
    return fail(key, 'Protected physical return is unavailable until its reviewed database migration is installed.')
  }
  // The request may have settled before a network error. When already settled
  // the read-only context is ineligible, but the exact original operation can
  // still be replayed safely: the protected writer and reconciliation both
  // validate immutable operation IDs, actor and evidence before returning.
  if (context.state === 'available' &&
      (context.stockBalance !== Number(expectedBalance) ||
       context.version !== Number(expectedVersion) ||
       Number(qtyText) > context.inTransit ||
       (context.baseUnit !== 'meter' && context.baseUnit !== 'milliliter' && !whole.test(qtyText)) ||
       groups.some(group => group.unit !== context.packageUnit))) {
    return fail(key, 'Return context changed or the selected base units are invalid. Refresh the evidence.')
  }
  const expected = Number(expectedBalance) + Number(qtyText)
  const counted = groups.reduce((sum: number, group: { count: number; remaining: number }) =>
    sum + group.count * group.remaining, 0)
  if (!Number.isFinite(counted) || Math.abs(counted - expected) > 0.00001) {
    return fail(key, 'The physical packages after return must equal the resulting source inventory.')
  }
  const { supabase } = await requireSuperAdmin()
  const response = await supabase.rpc('settle_interbranch_package_return', {
    p_transfer: transferId, p_quantity_base: Number(qtyText), p_operation: key,
    p_reason: reason, p_evidence_reference: evidenceRef, p_expected_balance: Number(expectedBalance),
    p_expected_version: Number(expectedVersion), p_packages: groups, p_evidence: evidence,
    p_reconciliation_operation: reconciliationId,
  })
  if (response.error) return fail(key, missing(response.error.code)
    ? 'Protected physical return is unavailable until its reviewed database migration is installed.'
    : response.error.code === 'PT409' ? 'Transfer or counted package inventory changed. Refresh before retrying.'
      : response.error.code === '42501' ? 'Active Super Admin authorization required.'
        : response.error.code === '22023' ? 'Actual return and package counts must exactly reconcile.'
          : response.error.code === '23505' ? 'A prior return request identifier was used for different evidence.'
            : 'Physical return outcome is uncertain. Retry with the same operation identifier.')
  const data = response.data
  if (!data || typeof data !== 'object' || Array.isArray(data) ||
      data.id !== transferId || data.event !== 'returned' || data.source_package_verified !== true) {
    return fail(key, 'The protected physical return was not confirmed. Retry this operation.')
  }
  revalidatePath('/super-admin/inventory/transfers')
  revalidatePath('/super-admin/inventory')
  revalidatePath('/staff/inventory')
  return { status: 'success', key: randomUUID(),
    message: 'Returned stock and complete source physical package count recorded together.' }
}
