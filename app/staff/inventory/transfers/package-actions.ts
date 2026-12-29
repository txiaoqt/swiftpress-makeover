'use server'

import { randomUUID } from 'node:crypto'
import { revalidatePath } from '@/web/invalidation'

import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { readPackageChoices, readPackageReceipt, type PackageChoices, type PackageReceipt } from '../../../../lib/inventory/package-transfer-read'
import type { TransferActionState } from '../../../../lib/inventory/transfer-actions'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const positive = /^[1-9]\d{0,9}$/
const natural = /^(?:0|[1-9]\d{0,9})$/
const precise = /^(?:0|[1-9]\d{0,9})(?:\.\d{1,4})?$/
const missing = (code?: string) => code === 'PGRST202' || code === '42883'
const field = (data: FormData, name: string) => {
  const value = data.get(name)
  return typeof value === 'string' ? value.trim() : ''
}
const failure = (key: string, message: string): TransferActionState =>
  ({ status: 'error', key, message })
const success = (message: string): TransferActionState =>
  ({ status: 'success', key: randomUUID(), message })
const refresh = () => {
  revalidatePath('/staff/inventory/transfers')
  revalidatePath('/super-admin/inventory/transfers')
  revalidatePath('/staff/inventory')
  revalidatePath('/super-admin/inventory')
}

/** Safe read: a missing additive database contract never falls back to unverified certification. */
export async function loadSourcePhysicalPackages(transferId: string): Promise<PackageChoices> {
  if (!uuid.test(transferId)) throw Error('Invalid transfer identifier.')
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_interbranch_package_source_choices', {
    p_transfer: transferId,
  })
  if (error && missing(error.code)) return { state: 'unavailable' }
  if (error) throw Error('Physical package availability could not be verified.')
  return readPackageChoices(data)
}

export async function loadPhysicalReceipt(transferId: string): Promise<PackageReceipt> {
  if (!uuid.test(transferId)) throw Error('Invalid transfer identifier.')
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_interbranch_package_receipt', {
    p_transfer: transferId,
  })
  if (error && missing(error.code)) return { state: 'unavailable' }
  if (error) throw Error('Physical receipt evidence is unavailable.')
  return readPackageReceipt(data)
}

/** Captures source's operator-identified actual packages; never guesses from request unit. */
export async function approveWithPhysicalPackages(state: TransferActionState, form: FormData): Promise<TransferActionState> {
  const key = field(form, 'operation_id')
  const transferId = field(form, 'transfer_id')
  const quantity = field(form, 'quantity')
  const reason = field(form, 'reason')
  const raw = field(form, 'physical_selection')
  const expectedVersion = field(form, 'source_version')
  if (!uuid.test(key) || key !== state.key || !uuid.test(transferId) ||
      !positive.test(quantity) || reason.length > 200 || raw.length > 18000 ||
      !/^\d{1,15}$/.test(expectedVersion) || !Number.isSafeInteger(Number(expectedVersion)))
    return failure(state.key, 'Invalid transfer or physical-package request.')
  let rows: unknown
  try { rows = JSON.parse(raw) } catch { return failure(key, 'Physical package details are invalid.') }
  if (!Array.isArray(rows) || rows.length < 1 || rows.length > 100)
    return failure(key, 'Select the actual packages to dispatch.')
  const seen = new Set<string>()
  const valid = rows.every(value => {
    if (!value || typeof value !== 'object' || Array.isArray(value)) return false
    const row = value as Record<string, unknown>
    if (Object.keys(row).sort().join() !== 'batch_id,opened_base,unopened' ||
        typeof row.batch_id !== 'string' || !/^[1-9]\d{0,17}$/.test(row.batch_id) ||
        typeof row.unopened !== 'string' || !natural.test(row.unopened) ||
        typeof row.opened_base !== 'string' || !precise.test(row.opened_base) ||
        (row.unopened === '0' && Number(row.opened_base) === 0) || seen.has(row.batch_id))
      return false
    seen.add(row.batch_id)
    return true
  })
  if (!valid) return failure(key, 'Enter actual, unique package counts and opened contents.')

  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('approve_interbranch_stock_with_packages', {
    p_transfer: transferId,
    p_selected: Number(quantity),
    p_operation: key,
    p_reason: reason || null,
    p_selection: rows,
    p_expected_source_version: Number(expectedVersion),
  })
  if (error) {
    return failure(key, missing(error.code)
      ? 'Physical-package transfers are unavailable until their approved database migration is installed.'
      : error.code === 'PT409' ? 'Stock, package evidence, or transfer state changed. Refresh the package choices.'
        : error.code === '42501' ? 'Your branch is not authorized for this dispatch.'
          : error.code === '22023' ? 'Selected physical packages must exactly match the requested stock.'
            : error.code === '23505' ? 'This identifier was already used for different evidence.'
              : 'Approval outcome could not be confirmed. Retry with the same operation identifier.')
  }
  if (!data || typeof data !== 'object' || Array.isArray(data)) return failure(key,'Approval outcome could not be confirmed.')
  const result = data as Record<string,unknown>
  if (result.id !== transferId || result.contract_version !== 'atomic-v1' ||
      result.requested_action !== 'approve' ||
      !(result.status === 'settled' && result.package_receipt_pending === true ||
        result.status === 'rejected' && result.rejection_code === 'INSUFFICIENT_STOCK'))
    return failure(key, 'Protected package decision did not return the expected contract.')
  refresh()
  return result.status === 'settled'
    ? success('Stock transferred. Source packages traced; receiving branch must confirm physical packages.')
    : success('The request was rejected by the source stock safety bounds. No transfer occurred.')
}

/** Recipient attests the real physical contents; this does not move stock again. */
export async function confirmPhysicalPackages(state: TransferActionState, form: FormData): Promise<TransferActionState> {
  const key = field(form, 'operation_id')
  const transferId = field(form, 'transfer_id')
  const versionText = field(form, 'expected_version')
  if (!uuid.test(key) || key !== state.key || !uuid.test(transferId) ||
      !/^\d{1,15}$/.test(versionText) || !Number.isSafeInteger(Number(versionText)) ||
      field(form, 'physical_confirmation') !== 'yes')
    return failure(state.key, 'Confirm the actual received packages before submitting.')
  const { supabase } = await requireBranchAdmin()
  // Reload protected manifest; never trust browser-supplied receipt JSON.
  const current = await supabase.rpc('get_interbranch_package_receipt', { p_transfer: transferId })
  if (current.error) return failure(key, 'Physical manifest could not be rechecked.')
  const verifiedRead = readPackageReceipt(current.data)
  if (verifiedRead.state !== 'record' || verifiedRead.id !== transferId ||
      !['awaiting_receipt','verified','recorded_unverified'].includes(verifiedRead.status) ||
      verifiedRead.expected_version !== Number(versionText)) {
    return failure(key, 'Physical receipt changed. Refresh before confirming.')
  }
  const raw = current.data as Record<string,unknown>
  const response = await supabase.rpc('confirm_interbranch_package_receipt', {
    p_transfer: transferId, p_operation: key,
    p_received: raw.packages, p_expected_version: Number(versionText),
  })
  if (response.error) {
    return failure(key, missing(response.error.code)
      ? 'Physical-package receipt is unavailable until the database migration is installed.'
      : response.error.code === 'PT409' ? 'Physical receipt or package balance changed. Refresh and inspect again.'
        : response.error.code === '42501' ? 'Only the receiving Branch Admin can confirm these packages.'
          : 'Receipt outcome could not be confirmed. Retry with the same operation identifier.')
  }
  if (!response.data || typeof response.data !== 'object' || Array.isArray(response.data))
    return failure(key,'Physical receipt outcome could not be confirmed.')
  const result = response.data as Record<string, unknown>
  if (result.id !== transferId || !['verified','recorded_unverified'].includes(String(result.receipt_status)))
    return failure(key,'The protected receipt outcome was unexpected.')
  refresh()
  return result.receipt_status === 'verified'
    ? success('Physical packages confirmed and verified against the previously trusted destination stock.')
    : success('Physical receipt recorded. Existing destination stock remains Unverified until fully counted.')
}

/**
 * Protected, durable physical discrepancy report. Does NOT move stock or
 * certify any physical package; only the receiving Branch Admin can report.
 */
export async function reportPhysicalPackageDiscrepancy(
  state: TransferActionState, form: FormData,
): Promise<TransferActionState> {
  const key = field(form, 'operation_id')
  const transferId = field(form, 'transfer_id')
  const versionText = field(form, 'expected_version')
  const reason = field(form, 'reason')
  const raw = field(form, 'observed_packages')
  if (!uuid.test(key) || key !== state.key || !uuid.test(transferId) ||
      !/^\d{1,15}$/.test(versionText) || !Number.isSafeInteger(Number(versionText)) ||
      reason.length < 10 || reason.length > 200 || raw.length > 18000 ||
      field(form, 'physical_confirmation') !== 'yes') {
    return failure(state.key, 'Provide exact observed packages and a reason (10–200 characters).')
  }
  let observed: unknown
  try { observed = JSON.parse(raw) } catch {
    return failure(key, 'Observed package evidence is invalid.')
  }
  if (!Array.isArray(observed) || observed.length > 100 ||
      observed.some(value => {
        if (!value || typeof value !== 'object' || Array.isArray(value)) return true
        const r = value as Record<string, unknown>
        return Object.keys(r).sort().join() !== 'capacity,count,remaining,unit,unopened' ||
          typeof r.unit !== 'string' || !/^[a-z][a-z_]{0,30}$/.test(r.unit) ||
          typeof r.unopened !== 'boolean' ||
          !(typeof r.capacity === 'string' && precise.test(r.capacity)) ||
          !(typeof r.remaining === 'string' && precise.test(r.remaining)) ||
          !(typeof r.count === 'string' && positive.test(r.count)) ||
          Number(r.capacity) <= 0 || Number(r.remaining) > Number(r.capacity) ||
          r.unopened && Number(r.remaining) !== Number(r.capacity) ||
          !r.unopened && r.count !== '1'
      })) return failure(key, 'Enter exact physically observed package contents.')

  const { supabase } = await requireBranchAdmin()
  const current = await supabase.rpc('get_interbranch_package_receipt', { p_transfer: transferId })
  if (current.error) return failure(key, 'Receiving manifest could not be checked. Refresh.')
  let receipt: PackageReceipt
  try { receipt = readPackageReceipt(current.data) } catch {
    return failure(key, 'Receiving manifest is not valid. Refresh.')
  }
  if (receipt.state !== 'record' || receipt.id !== transferId ||
      !['awaiting_receipt','discrepancy_reported'].includes(receipt.status) ||
      receipt.expected_version !== Number(versionText)) {
    return failure(key, 'Physical receipt changed. Refresh before reporting.')
  }
  const response = await supabase.rpc('report_interbranch_package_discrepancy', {
    p_transfer: transferId, p_operation: key, p_observed: observed,
    p_reason: reason, p_expected_version: Number(versionText),
  })
  if (response.error) return failure(key, missing(response.error.code)
    ? 'Discrepancy reporting is unavailable until the migration is approved and installed.'
    : response.error.code === 'PT409' ? 'Manifest or reported packages conflict. Refresh and inspect again.'
      : response.error.code === '42501' ? 'Receiving Branch Admin authorization is required.'
        : response.error.code === '23505' ? 'This discrepancy was already recorded with different evidence.'
          : 'Report outcome is uncertain. Retry with the same operation identifier.')
  const result = response.data
  if (!result || typeof result !== 'object' || Array.isArray(result) ||
      result.id !== transferId || result.receipt_status !== 'discrepancy_reported') {
    return failure(key, 'The discrepancy outcome could not be confirmed. Retry this request.')
  }
  refresh()
  return success('Physical discrepancy recorded for authorized resolution. No stock quantity or package verification was changed.')
}
