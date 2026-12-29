'use server'
import { revalidatePath } from '@/web/invalidation'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { parseStandardPricing } from '../../../lib/super-admin/standard-pricing'
export type PricingActionState = { status: 'idle' | 'success' | 'error'; message: string }
export async function updateStandardPricing(_state: PricingActionState, form: FormData): Promise<PricingActionState> {
  const { supabase } = await requireSuperAdmin()
  const read = (key: string) => { const v = form.get(key); if (typeof v !== 'string') throw new Error('Invalid pricing input.'); return v }
  let args: Record<string, unknown>
  try {
    const group = read('group'), size = read('paper_size')
    if (!['bw_base', 'bw_visual', 'colored'].includes(group) || (group === 'colored' ? !['short', 'a4', 'long', 'a5'].includes(size) : size !== '')) throw new Error('Invalid pricing selector.')
    const money = (key: string) => { const v = read(key); if (!/^(?:0|[1-9]\d{0,9})(?:\.\d{1,2})?$/.test(v)) throw new Error('Enter valid nonnegative amounts with at most two decimal places.'); return v }
    const provisional = read('is_provisional')
    if (!['true', 'false'].includes(provisional) || read('confirmed') !== 'true') throw new Error('Confirm the complete pricing change.')
    const expected: unknown = JSON.parse(read('expected'))
    if (!Array.isArray(expected) || expected.length < 3 || expected.length > 4) throw new Error('Refresh pricing before saving.')
    args = { p_group: group, p_size: size || null, p_base: money('base'), p_surcharge: money('surcharge'), p_provisional: provisional === 'true', p_expected: expected }
  } catch (error) { return { status: 'error', message: error instanceof Error ? error.message : 'Invalid pricing input.' } }
  const { error } = await supabase.rpc('replace_super_admin_standard_pricing_group', args)
  if (error) return { status: 'error', message: error.code === 'PT409' ? 'Pricing changed. Refresh and review current prices before saving.' : ['PGRST202', '42883'].includes(error.code) ? 'Standard Pricing is temporarily unavailable.' : 'Pricing could not be saved.' }
  const reread = await supabase.rpc('get_super_admin_standard_pricing')
  if (reread.error || !parseStandardPricing(reread.data)) return { status: 'error', message: 'The authoritative pricing refresh failed. Refresh before making another change.' }
  revalidatePath('/super-admin/configuration')
  return { status: 'success', message: 'Pricing saved and verified.' }
}
