'use server'

import { revalidatePath } from '@/web/invalidation'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { getPhysicalInventoryConfiguration } from '../../../lib/super-admin/physical-inventory-configuration'

export type PhysicalConfigurationState = {
  status: 'idle' | 'error' | 'success'; message: string
  savedPackage?: { reporting_unit: string; capacity: number }
}
const read = (form: FormData, key: string) => typeof form.get(key) === 'string' ? String(form.get(key)).trim() : ''
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
function numeric(form: FormData, key: string, whole: boolean, positive: boolean): string {
  const text = read(form, key)
  if (!(whole ? /^\d+$/ : /^\d+(?:\.\d{1,4})?$/).test(text) || Number(text) > 9999999999 ||
      (positive ? Number(text) <= 0 : Number(text) < 0)) throw new Error(`Enter a valid ${whole ? 'whole ' : ''}quantity for ${key.replaceAll('_', ' ')}.`)
  return text
}
const fail = (message: string): PhysicalConfigurationState => ({ status: 'error', message })
function refresh() {
  revalidatePath('/super-admin/configuration')
  revalidatePath('/super-admin/inventory')
  revalidatePath('/staff/inventory')
}

export async function updateInventoryPackageAction(_state: PhysicalConfigurationState, form: FormData): Promise<PhysicalConfigurationState> {
  const { supabase } = await requireSuperAdmin()
  const configuration = await getPhysicalInventoryConfiguration()
  if (!configuration) return fail('Inventory Units is unavailable until the physical inventory migration is applied.')
  const item = configuration.items.find(item => item.id === read(form, 'inventory_item_id'))
  if (!item?.is_active) return fail('Active inventory item unavailable.')
  let capacity: string
  try { capacity = numeric(form, 'capacity', item.base_unit !== 'meter', true) } catch (error) { return fail((error as Error).message) }
  let expected: unknown
  try { expected = JSON.parse(read(form, 'expected')) } catch { return fail('Invalid configuration request. Refresh and retry.') }
  const { error } = await supabase.rpc('set_super_admin_inventory_package', {
    p_item_id: item.id, p_reporting_unit: read(form, 'reporting_unit'), p_capacity: capacity, p_expected: expected,
  })
  if (error) return fail((error.code === 'PT409' || error.code === '40001') ? 'The conversion changed. Refresh before editing.' : 'The inventory package conversion could not be updated.')
  refresh()
  return { status: 'success', message: 'Package conversion updated. Stock and history were preserved.',
    // The successful RPC validates and stores these exact inputs without rounding.
    savedPackage: { reporting_unit: read(form, 'reporting_unit'), capacity: Number(capacity) },
  }
}

export async function configurePrinterInkAction(_state: PhysicalConfigurationState, form: FormData): Promise<PhysicalConfigurationState> {
  const { supabase } = await requireSuperAdmin()
  const capabilities = await getPhysicalInventoryConfiguration()
  if (!capabilities) return fail('Ink Configuration is unavailable until the physical inventory migration is applied.')
  const pool = read(form, 'pool'); const requestId = read(form, 'request_id')
  if (!['standard','tarpaulin'].includes(pool) || !uuid.test(requestId)) return fail('Invalid cutover request. Refresh and retry.')
  const codes = ['black_ink','cyan_ink','magenta_ink','yellow_ink'].map(code => pool === 'standard' ? code : `tarpaulin_${code}`)
  const active = codes.every(code => capabilities.items.some(item => item.code === code && item.is_active))
  const v5 = capabilities.physical_model_version === 5
  const estimate = (key: string) => v5 && read(form, key) === '' ? null : numeric(form, key, false, true)
  const configuration: Record<string, unknown> = {}
  let openings: Record<string, string>[]
  try {
    for (const code of codes) {
      const item = capabilities.items.find(item => item.code === code)
      const container = active ? item?.reporting_unit : read(form, `${code}_container_type`)
      if (!container || !['bottle','pack','cartridge'].includes(container)) return fail('Select Bottle, Package, or Cartridge for each channel.')
      configuration[code] = { container_type: container, capacity_ml: active ? String(item?.units_per_reporting_unit) : numeric(form, `${code}_capacity_ml`, true, true),
        minimum_threshold_ml: active ? '0' : numeric(form, `${code}_minimum_threshold_ml`, true, false),
        ...(pool === 'tarpaulin' ? { ml_per_square_foot: estimate(`${code}_ml_per_square_foot`) } : {}) }
    }
    if (pool === 'standard') {
      for (const key of ['black_ml_per_coverage_equivalent','equal_cmy_ml_per_channel_coverage_equivalent','book_binding_medium_ml_per_page']) {
        configuration[key] = estimate(key)
      }
      configuration.photo_ml_per_piece = Object.fromEntries(capabilities.photo_sizes.map(size => [size,
        Object.fromEntries(codes.map(code => [code, estimate(`photo_${size}_${code}`)]))]))
    }
    openings = active ? [] : capabilities.branches.map(branch => ({ branch_id: branch.id,
      ...Object.fromEntries(codes.map(code => [code, numeric(form, `${branch.id}_${code}`, true, false)])) }))
  } catch (error) { return fail((error as Error).message) }
  if (active) {
    let expected: unknown
    try { expected = JSON.parse(read(form, 'expected_calibration')) } catch { return fail('Invalid calibration request. Refresh and retry.') }
    const { data, error } = await supabase.rpc('update_super_admin_printer_ink_calibration', { p_pool: pool, p_configuration: configuration, p_expected: expected })
    if (error || data?.configured !== true) return fail((error?.code === 'PT409' || error?.code === '40001') ? 'Calibration changed. Refresh before editing.' : 'Complete calibration could not be updated.')
    refresh()
    return { status: 'success', message: 'Ink calibration updated. Stock, openings, and historical snapshots were preserved.' }
  }
  const { data, error } = await supabase.rpc('configure_super_admin_printer_ink_cutover', {
    p_pool: pool, p_configuration: configuration, p_branch_openings: openings, p_request_id: requestId,
  })
  if (error || data?.activated !== true || data?.request_id !== requestId) return fail('Complete ink cutover could not be confirmed. Refresh and retry this request.')
  refresh()
  return { status: 'success', message: data.already_applied ? 'This cutover was already applied.' : 'All four ink channels activated with the explicit physical openings.' }
}
