import 'server-only'
import { requireSuperAdmin } from '../auth/super-admin'
import { parseStandardPricing, type StandardPricing } from './standard-pricing'
export async function getStandardPricing(): Promise<StandardPricing | null> {
  const { supabase } = await requireSuperAdmin()
  const { data, error } = await supabase.rpc('get_super_admin_standard_pricing')
  if (error?.code === 'PGRST202' || error?.code === '42883') return null
  if (error) throw new Error('Unable to load Standard Pricing.')
  const parsed = parseStandardPricing(data)
  if (!parsed) throw new Error('Invalid Standard Pricing response.')
  return parsed
}
