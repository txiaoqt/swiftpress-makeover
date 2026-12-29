'use server'

import { revalidatePath } from '@/web/invalidation'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'

export type ConfigurationActionState = { status: 'idle' | 'success' | 'error'; message: string }
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const read = (form: FormData, key: string): string => {
  const value = form.get(key)
  if (typeof value !== 'string') throw new Error(`Invalid ${key}.`)
  return value.trim()
}
const identifier = (form: FormData, key: string): string => {
  const value = read(form, key).toLowerCase()
  if (!uuidPattern.test(value)) throw new Error(`Invalid ${key}.`)
  return value
}
const bool = (form: FormData, key: string): boolean => {
  const value = read(form, key)
  if (value !== 'true' && value !== 'false') throw new Error(`Invalid ${key}.`)
  return value === 'true'
}
const money = (form: FormData, key: string, allowZero = true): number => {
  const raw = read(form, key)
  if (!/^(?:0|[1-9]\d*)(?:\.\d{1,2})?$/.test(raw)) throw new Error(`Enter a valid ${key} with at most two decimal places.`)
  const value = Number(raw)
  if (!Number.isFinite(value) || value < 0 || (!allowZero && value === 0)) throw new Error(`Invalid ${key}.`)
  return value
}
const integer = (form: FormData, key: string, minimum = 0, maximum = 2147483647): number => {
  const raw = read(form, key)
  if (!/^\d+$/.test(raw)) throw new Error(`Invalid ${key}.`)
  const value = Number(raw)
  if (!Number.isSafeInteger(value) || value < minimum || value > maximum) throw new Error(`Invalid ${key}.`)
  return value
}
const timestamp = (form: FormData, key: string): string => {
  const value = read(form, key)
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}/.test(value) || Number.isNaN(Date.parse(value))) throw new Error(`Invalid ${key}.`)
  return value
}
const matrix = (form: FormData, key: 'material_id' | 'size_id') => {
  let value: unknown
  try { value = JSON.parse(read(form, 'rates')) } catch { throw new Error('Enter a valid complete rate matrix.') }
  if (!Array.isArray(value) || value.length === 0 || !value.every((entry: unknown) =>
    typeof entry === 'object' && entry !== null && !Array.isArray(entry) &&
    typeof (entry as Record<string, unknown>)[key] === 'string' && uuidPattern.test((entry as Record<string, string>)[key]) &&
    typeof (entry as Record<string, unknown>).amount === 'number' && Number.isFinite((entry as Record<string, number>).amount) &&
    (entry as Record<string, number>).amount > 0 && /^(?:0|[1-9]\d*)(?:\.\d{1,2})?$/.test(String((entry as Record<string, number>).amount)) &&
    typeof (entry as Record<string, unknown>).is_provisional === 'boolean' &&
    Object.keys(entry).every((field) => [key, 'amount', 'is_provisional', 'provisional_note'].includes(field)) &&
    ((entry as Record<string, unknown>).provisional_note === undefined || typeof (entry as Record<string, unknown>).provisional_note === 'string'))) {
    throw new Error('Enter a complete rate matrix with positive amounts and explicit provisional states.')
  }
  return value.map((entry) => ({ ...entry, [key]: (entry as Record<string, string>)[key].toLowerCase() }))
}

export async function updateConfigurationAction(_state: ConfigurationActionState, form: FormData): Promise<ConfigurationActionState> {
  const { supabase } = await requireSuperAdmin()
  let rpcName: string
  let args: Record<string, unknown>
  try {
    const operation = read(form, 'operation')
    switch (operation) {
      case 'shop': {
        const shopName = read(form, 'shop_name')
        const tagline = read(form, 'tagline')
        if (!shopName || shopName.length > 200 || tagline.length > 500) throw new Error('Enter a shop name and a tagline of at most 500 characters.')
        rpcName = 'update_super_admin_shop_settings'
        args = { p_shop_name: shopName, p_tagline: tagline, p_show_pricing: bool(form, 'show_pricing'), p_expected_updated_at: timestamp(form, 'expected_updated_at') }
        break
      }
      case 'service': {
        const code = read(form, 'code')
        if (!['bw_print', 'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing'].includes(code)) throw new Error('Invalid service.')
        const target = bool(form, 'target')
        if (!target && read(form, 'confirmation') !== 'deactivate') throw new Error('Confirm service deactivation.')
        rpcName = 'set_super_admin_service_active'
        args = { p_code: code, p_expected: bool(form, 'expected'), p_target: target }
        break
      }
      case 'document_rate':
        rpcName = 'replace_super_admin_document_print_rate'
        args = { p_id: identifier(form, 'id'), p_amount: money(form, 'amount'), p_provisional: bool(form, 'is_provisional') }
        break
      case 'book_rate': {
        const policy = read(form, 'partial_block_policy')
        if (!['started_block', 'completed_block'].includes(policy)) throw new Error('Invalid block policy.')
        rpcName = 'replace_super_admin_book_binding_rate'
        args = { p_id: identifier(form, 'id'), p_base_page_limit: integer(form, 'base_page_limit', 1), p_base_amount: money(form, 'base_amount', false), p_additional_block_pages: integer(form, 'additional_block_pages', 1), p_additional_block_amount: money(form, 'additional_block_amount'), p_policy: policy, p_title_line_threshold: integer(form, 'title_line_threshold', 1, 32767), p_name_count_threshold: integer(form, 'name_count_threshold', 1, 32767), p_cover_surcharge_amount: money(form, 'cover_surcharge_amount'), p_provisional: bool(form, 'is_provisional') }
        break
      }
      case 'photo_rate':
        rpcName = 'replace_super_admin_photo_print_rate'
        args = { p_id: identifier(form, 'id'), p_amount: money(form, 'amount'), p_provisional: bool(form, 'is_provisional') }
        break
      case 'finishing_active': {
        const code = read(form, 'code')
        if (!['staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short'].includes(code)) throw new Error('Invalid finishing option.')
        rpcName = 'set_super_admin_finishing_active'
        args = { p_code: code, p_expected: bool(form, 'expected'), p_target: bool(form, 'target') }
        break
      }
      case 'finishing_rate':
        rpcName = 'replace_super_admin_finishing_rate'
        args = { p_id: identifier(form, 'id'), p_amount: money(form, 'amount'), p_provisional: bool(form, 'is_provisional') }
        break
      case 'tarpaulin_settings':
        rpcName = 'update_super_admin_tarpaulin_settings'
        args = { p_min_short: money(form, 'minimum_short_side_ft', false), p_min_long: money(form, 'minimum_long_side_ft', false), p_max_short: money(form, 'maximum_short_side_ft', false), p_max_long: money(form, 'maximum_long_side_ft', false), p_min_area: money(form, 'minimum_billable_area_sq_ft', false), p_increment: money(form, 'dimension_increment_ft', false), p_max_quantity: integer(form, 'maximum_quantity', 1), p_dpi: integer(form, 'recommended_resolution_dpi', 1), p_expected_updated_at: timestamp(form, 'expected_updated_at') }
        break
      case 'create_size': {
        const code = read(form, 'code')
        const label = read(form, 'display_label')
        if (!/^[a-z0-9_]{1,60}$/.test(code) || !label || label.length > 120) throw new Error('Enter a valid size code and label.')
        rpcName = 'create_super_admin_tarpaulin_size'
        args = { p_code: code, p_short: money(form, 'short_side_ft', false), p_long: money(form, 'long_side_ft', false), p_label: label, p_sort: integer(form, 'sort_order', 0, 32767), p_provisional: bool(form, 'is_provisional'), p_rates: matrix(form, 'material_id') }
        break
      }
      case 'size_active': {
        const target = bool(form, 'target')
        if (!target && read(form, 'confirmation') !== 'deactivate') throw new Error('Confirm size deactivation.')
        rpcName = 'set_super_admin_tarpaulin_size_active'
        args = { p_id: identifier(form, 'id'), p_expected: bool(form, 'expected'), p_target: target, p_rates: target ? matrix(form, 'material_id') : null }
        break
      }
      case 'material_active': {
        const target = bool(form, 'target')
        if (!target && read(form, 'confirmation') !== 'deactivate') throw new Error('Confirm material deactivation.')
        rpcName = 'set_super_admin_tarpaulin_material_active'
        args = { p_id: identifier(form, 'id'), p_expected: bool(form, 'expected'), p_target: target, p_rates: target ? matrix(form, 'size_id') : null }
        break
      }
      case 'default_material':
        rpcName = 'set_super_admin_tarpaulin_default_material'
        args = { p_expected: identifier(form, 'expected'), p_target: identifier(form, 'target') }
        break
      case 'tarpaulin_rate': {
        const note = read(form, 'provisional_note')
        if (note.length > 500) throw new Error('Provisional note is too long.')
        rpcName = 'replace_super_admin_tarpaulin_rate'
        args = { p_id: identifier(form, 'id'), p_amount: money(form, 'amount', false), p_provisional: bool(form, 'is_provisional'), p_note: note }
        break
      }
      case 'addon_active': {
        const code = read(form, 'code')
        if (!['four_corner_eyelets', 'perimeter_eyelets', 'hemming_all_sides', 'layout_design'].includes(code)) throw new Error('Invalid add-on.')
        rpcName = 'set_super_admin_tarpaulin_addon_active'
        args = { p_code: code, p_expected: bool(form, 'expected'), p_target: bool(form, 'target') }
        break
      }
      case 'addon_rate':
        rpcName = 'replace_super_admin_tarpaulin_addon_rate'
        args = { p_id: identifier(form, 'id'), p_amount: money(form, 'amount'), p_min_seconds: integer(form, 'minimum_extra_seconds'), p_max_seconds: integer(form, 'maximum_extra_seconds'), p_provisional: bool(form, 'is_provisional') }
        break
      case 'photo_etc': {
        const { getPhysicalInventoryConfiguration } = await import('../../../lib/super-admin/physical-inventory-configuration')
        if ((await getPhysicalInventoryConfiguration())?.physical_model_version !== 5) throw new Error('Photo ETC editing requires V5 configuration.')
        let expected: unknown
        try { expected = JSON.parse(read(form, 'expected')) } catch { throw new Error('Invalid Photo ETC request.') }
        rpcName = 'set_super_admin_photo_etc'
        args = { p_id: identifier(form, 'id'), p_print_seconds: integer(form, 'print_seconds', 1), p_preparation_seconds: read(form, 'mode') === 'package' ? integer(form, 'preparation_seconds', 1) : null, p_expected: expected }
        break
      }
      case 'etc':
        rpcName = 'replace_super_admin_global_etc_baseline'
        args = { p_id: identifier(form, 'id'), p_min_seconds: integer(form, 'minimum_duration_seconds'), p_max_seconds: integer(form, 'maximum_duration_seconds'), p_provisional: bool(form, 'is_provisional') }
        break
      case 'promote': {
        const kind = read(form, 'kind')
        if (!['service', 'coverage_tier', 'document_rate', 'book_binding_rate', 'photo_option', 'photo_print_rate', 'finishing_rate', 'tarpaulin_settings', 'tarpaulin_size', 'tarpaulin_material', 'tarpaulin_rate', 'tarpaulin_addon_option', 'tarpaulin_addon_rate', 'etc_baseline'].includes(kind)) throw new Error('Invalid provisional item.')
        const raw = read(form, 'identifier')
        const id = ['service', 'tarpaulin_addon_option', 'tarpaulin_settings'].includes(kind) ? raw : raw.toLowerCase()
        if (kind === 'tarpaulin_settings' ? id !== '1' : ['service', 'tarpaulin_addon_option'].includes(kind) ? !/^[a-z0-9_]+$/.test(id) : !uuidPattern.test(id)) throw new Error('Invalid provisional identifier.')
        if (kind === 'service' && !['bw_print', 'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing'].includes(id)) throw new Error('Invalid service.')
        if (kind === 'tarpaulin_addon_option' && !['four_corner_eyelets', 'perimeter_eyelets', 'hemming_all_sides', 'layout_design'].includes(id)) throw new Error('Invalid Tarpaulin add-on.')
        rpcName = 'promote_super_admin_configuration_item'
        args = { p_kind: kind, p_identifier: id }
        break
      }
      default: throw new Error('Unknown configuration operation.')
    }
  } catch (error) {
    return { status: 'error', message: error instanceof Error ? error.message : 'Invalid configuration input.' }
  }
  const { error } = await supabase.rpc(rpcName, args)
  if (error) return { status: 'error', message: (error.code === 'PT409' || error.code === '40001') ? 'Configuration changed. Refresh the page and retry.' : 'Unable to save configuration. Check the current values and try again.' }
  revalidatePath('/super-admin')
  revalidatePath('/super-admin/configuration')
  if (read(form, 'operation') === 'shop') {
    revalidatePath('/', 'layout')
    revalidatePath('/dashboard')
    revalidatePath('/order/draft/[submissionId]', 'page')
    revalidatePath('/guest/order/draft/[submissionId]/configuration', 'page')
  }
  return { status: 'success', message: 'Global configuration saved.' }
}
