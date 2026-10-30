'use server'

import { randomUUID } from 'node:crypto'
import { revalidatePath } from 'next/cache'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { parseInventorySnapshot } from '../../../lib/super-admin/inventory-administration'
import type { InventoryActionState } from './actions'
import { isPhotoPaper, photoPhysicalCount } from '../../../lib/inventory/photo-paper'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const text = (form: FormData, key: string) => { const value = form.get(key); return typeof value === 'string' ? value.trim() : '' }
function quantity(value: string): number | null {
  if (!/^\d{1,10}(?:\.\d{1,4})?$/.test(value)) return null
  const n = Number(value)
  return Number.isFinite(n) && n <= 9999999999.9999 ? n : null
}

export type PackageReconciliationState = InventoryActionState & { outcome?: 'unresolved' | 'rejected' | 'recorded' | 'verified' }

export async function reconcileInventoryPackagesAction(state: InventoryActionState, form: FormData): Promise<PackageReconciliationState> {
  const { supabase } = await requireSuperAdmin()
  const fail = (message: string, outcome: PackageReconciliationState['outcome'] = 'unresolved'): PackageReconciliationState => ({ status: 'error', message, idempotencyKey: state.idempotencyKey, outcome })
  const branch = text(form, 'branch_id'), itemId = text(form, 'inventory_item_id'), request = text(form, 'idempotency_key')
  // Old frozen requests retain their original evidence byte-for-byte. New forms
  // supply optional notes; actor, time and package details are recorded by SQL.
  const notes = text(form, 'notes')
  const evidence = form.has('notes') ? `Administrator confirmed a physical count of these packages and contents.${notes ? ` Notes: ${notes}` : ''}` : text(form, 'evidence')
  const balance = quantity(text(form, 'expected_balance'))
  const versionText = text(form, 'expected_version'), countText = text(form, 'group_count')
  const version = Number(versionText), groups = Number(countText)
  if (!uuid.test(branch) || !uuid.test(itemId) || !uuid.test(request) || request !== state.idempotencyKey ||
      balance === null || !/^\d+$/.test(versionText) || !Number.isSafeInteger(version) || version < 0 ||
      !/^\d+$/.test(countText) || !Number.isSafeInteger(groups) || groups < 0 || groups > 100 ||
      !evidence || evidence.length > 2000 || notes.length > 1800 || form.has('notes') && typeof form.get('notes') !== 'string' || text(form, 'physically_verified') !== 'yes') return fail('Enter and confirm the physical package count.', 'rejected')
  const snapshot = await supabase.rpc('get_super_admin_inventory', { p_branch_id: branch })
  if (snapshot.error) return fail('Unable to verify inventory. Refresh the page.')
  let item
  try { item = parseInventorySnapshot(snapshot.data, branch).items.find(row => row.inventory_item_id === itemId) }
  catch { return fail('Unable to verify inventory. Refresh the page.') }
  const configuredUnits = item?.base_unit === 'milliliter' ? ['bottle', 'pack', 'cartridge'] : item?.base_unit === 'sheet' ? ['ream'] : item?.base_unit === 'piece' ? ['pack'] : []
  const photo = !!item && isPhotoPaper(item.code)
  if (!item?.item_is_active || (photo ? item.base_unit !== 'sheet' || item.logical_photo_paper?.contract_version !== 1 : !item.logical_packages || item.logical_packages.contract_version !== 1 ||
      !item.reporting_unit || !configuredUnits.includes(item.reporting_unit))) {
    return fail('Physical package verification is temporarily unavailable.')
  }
  let packages: Array<{ unit: string; capacity: number | null; count: number; remaining: number; unopened: boolean }> = []
  if (photo) {
    try {
      packages = photoPhysicalCount(JSON.parse(text(form, 'photo_groups')), balance).groups
      if (packages.length !== groups) throw new Error('Group count differs')
    } catch { return fail('Check the counted whole sheets, partial sheets and original pack capacities.', 'rejected') }
  }
  for (let index = 0; !photo && index < groups; index++) {
    const prefix = `group_${index}_`, kind = text(form, `${prefix}kind`), unit = text(form, `${prefix}unit`)
    const countValue = text(form, `${prefix}count`), capacityValue = text(form, `${prefix}capacity`)
    const n = Number(countValue), capacity = capacityValue ? quantity(capacityValue) : null
    const remaining = kind === 'unopened' ? capacity : quantity(text(form, `${prefix}remaining`))
    // The RPC distinguishes immutable historical replays from new requests and
    // enforces the current Reporting Unit for new evidence under its item lock.
    if (!configuredUnits.includes(unit) || !['unopened', 'opened'].includes(kind) || !/^\d+$/.test(countValue) ||
        !Number.isSafeInteger(n) || n <= 0 || n > 9999999999 || kind === 'opened' && n !== 1 ||
        capacityValue && (capacity === null || capacity <= 0) || kind === 'unopened' && capacity === null ||
        remaining === null || remaining <= 0 || capacity !== null && remaining > capacity ||
        item.base_unit !== 'milliliter' && (!Number.isInteger(remaining) || capacity !== null && !Number.isInteger(capacity))) {
      return fail('Check each original package capacity, count, and remaining contents.', 'rejected')
    }
    packages.push({ unit, capacity, count: n, remaining, unopened: kind === 'unopened' })
  }
  const { data, error } = await supabase.rpc('reconcile_inventory_packages', {
    p_branch: branch, p_item: itemId, p_expected_balance: balance, p_expected_version: version,
    p_packages: packages, p_evidence: evidence, p_request: request,
  })
  if (error) {
    if (['PGRST202', '42883'].includes(error.code)) return fail('Physical package verification is temporarily unavailable.')
    if (error.code === 'PT409') return fail('Inventory changed. Refresh and verify the physical count again.', 'rejected')
    if (error.code === '22023') return fail('New package evidence must use the current configured package unit and exactly equal the recorded Base stock.', 'rejected')
    if (error.code === '42501') return fail('Active Super Admin authority is required.')
    if (error.code === '23505') return fail('This request was already used for a different count. Refresh the page.', 'rejected')
    return fail('The outcome could not be confirmed. Retry the same request before entering a different count.', 'unresolved')
  }
  if (!data || typeof data !== 'object' || Array.isArray(data) || typeof data.already_applied !== 'boolean' ||
      (data.version !== undefined && (!Number.isSafeInteger(data.version) || data.version < 1)) || !data.already_applied && data.version === undefined) {
    return fail('The verification result could not be confirmed. Retry the same request.', 'unresolved')
  }
  const refreshed = await supabase.rpc('get_super_admin_inventory', { p_branch_id: branch })
  let current
  try {
    if (refreshed.error) throw new Error('Failed reread')
    current = parseInventorySnapshot(refreshed.data, branch).items.find(row => row.inventory_item_id === itemId)
    if (!current) throw new Error('Missing reread')
  } catch { return fail('The count was recorded, but inventory could not be refreshed. Retry the same request.', 'recorded') }
  // The protected RPC advances the submitted tracking version exactly once.
  // A historical replay acknowledges that request, not today's physical count.
  const confirmedVersion = version + 1
  const accounting = photo ? current.logical_photo_paper : current.logical_packages
  if (!current.item_is_active || accounting?.contract_version !== 1 || accounting.status !== 'verified' ||
      accounting.version !== confirmedVersion || current.quantity_on_hand !== balance ||
      (data.version !== undefined && data.version !== confirmedVersion)) {
    return fail(data.already_applied
      ? 'This physical count was already recorded, but it does not confirm the current stock. Refresh inventory and verify the physical count again.'
      : 'The count was recorded, but current package verification could not be confirmed. Refresh inventory and verify the physical count again.', 'recorded')
  }
  revalidatePath('/super-admin/inventory')
  revalidatePath('/staff/inventory')
  return { status: 'success', message: data.already_applied ? 'This physical count was already recorded. Current package count verified.' : 'Physical package count verified. Base stock was unchanged.', idempotencyKey: randomUUID(), outcome: 'verified' }
}
