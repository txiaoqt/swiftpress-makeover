import 'server-only'
import { requireSuperAdmin } from '../auth/super-admin'

export type PhysicalInventoryItem = {
  id: string; code: string; display_name: string; category: string; base_unit: string
  reporting_unit: string | null; units_per_reporting_unit: number; is_active: boolean
}
export type PhysicalInventoryConfiguration = {
  version: 1; physical_model_version?: 5; defaults?: Record<string, unknown>; items: PhysicalInventoryItem[]; branches: { id: string; name: string }[]
  photo_sizes: string[]; rules: { item_code: string; service_code: string; active: boolean; parameters: Record<string, unknown> }[]
}

export async function getPhysicalInventoryConfiguration(): Promise<PhysicalInventoryConfiguration | null> {
  const { supabase } = await requireSuperAdmin()
  const { data, error } = await supabase.rpc('get_super_admin_physical_inventory_configuration')
  // Only absence of this exact additive RPC means the baseline database.
  if (error?.code === 'PGRST202' || error?.code === '42883') return null
  if (error) throw new Error('Unable to load physical inventory configuration.')
  const v5 = data?.physical_model_version
  if (v5 !== undefined) {
    const defaults = data.defaults
    const numeric = (value: unknown) => typeof value === 'number' && Number.isFinite(value) && value > 0 && Number.isSafeInteger(Math.round(value * 10000)) && Math.abs(value * 10000 - Math.round(value * 10000)) < 0.000001
    if (v5 !== 5 || !defaults || typeof defaults !== 'object' || Array.isArray(defaults) ||
        !['black_ml_per_coverage_equivalent', 'equal_cmy_ml_per_channel_coverage_equivalent', 'book_binding_medium_ml_per_page', 'tarpaulin_ml_per_square_foot'].every(key => numeric(defaults[key])) ||
        !defaults.photo || typeof defaults.photo !== 'object' || Array.isArray(defaults.photo) ||
        !Array.isArray(data.photo_sizes) || !data.photo_sizes.every((size: string) => numeric(defaults.photo[size]))) {
      throw new Error('Invalid V5 physical inventory capability.')
    }
  }
  if (!data || data.version !== 1 || !Array.isArray(data.items) || !Array.isArray(data.branches) ||
      !Array.isArray(data.photo_sizes) || !Array.isArray(data.rules) ||
      !data.items.every((item: PhysicalInventoryItem) => typeof item.id === 'string' && typeof item.code === 'string' &&
        typeof item.display_name === 'string' && typeof item.base_unit === 'string' && typeof item.is_active === 'boolean' &&
        (item.reporting_unit === null || typeof item.reporting_unit === 'string') &&
        Number.isFinite(item.units_per_reporting_unit) && item.units_per_reporting_unit > 0) ||
      !data.branches.every((branch: { id: string; name: string }) => typeof branch.id === 'string' && typeof branch.name === 'string') ||
      !data.photo_sizes.every((size: unknown) => typeof size === 'string') ||
      !data.rules.every((rule: PhysicalInventoryConfiguration['rules'][number]) => typeof rule.item_code === 'string' &&
        typeof rule.service_code === 'string' && typeof rule.active === 'boolean' && rule.parameters && typeof rule.parameters === 'object')) {
    throw new Error('Invalid physical inventory configuration response.')
  }
  return data
}
