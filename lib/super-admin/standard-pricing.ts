export type PricingGroupCode = 'bw_base' | 'bw_visual' | 'colored'
export type PricingRate = { id: string; tier_code: string; amount: number; is_provisional: boolean }
export type PricingGroup = { group: PricingGroupCode; paper_size: 'short' | 'a4' | 'long' | 'a5' | null; base: number; surcharge: number; rates: PricingRate[] }
export type StandardPricing = { version: 1; groups: PricingGroup[] }
const codes = {
  bw_base: ['bw_minimum', 'bw_quarter', 'bw_half', 'bw_whole'],
  bw_visual: ['bw_visual_quarter', 'bw_visual_medium', 'bw_visual_whole'],
  colored: ['colored_minimum', 'colored_quarter', 'colored_medium', 'colored_whole'],
}
const object = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)
const currency = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= 9999999999.99 && /^\d+(?:\.\d{1,2})?$/.test(String(v))
export function parseStandardPricing(v: unknown): StandardPricing | null {
  if (!object(v) || v.version !== 1 || !Array.isArray(v.groups) || v.groups.length !== 6) return null
  const expected = ['bw_base:', 'bw_visual:', 'colored:short', 'colored:a4', 'colored:long', 'colored:a5']
  const seen = new Set<string>(), ids = new Set<string>()
  for (const g of v.groups) {
    if (!object(g) || !['bw_base', 'bw_visual', 'colored'].includes(String(g.group)) || !currency(g.base) || !currency(g.surcharge) || !Array.isArray(g.rates)) return null
    const key = `${g.group}:${g.paper_size ?? ''}`
    if (!expected.includes(key) || seen.has(key) || (g.group !== 'colored' && g.paper_size !== null)) return null
    seen.add(key)
    const tiers = codes[g.group as PricingGroupCode]
    if (g.rates.length !== tiers.length) return null
    for (const [i, r] of g.rates.entries()) {
      if (!object(r) || typeof r.id !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(r.id) || ids.has(r.id) || r.tier_code !== tiers[i] || !currency(r.amount) || typeof r.is_provisional !== 'boolean' || Math.round(r.amount * 100) !== Math.round(g.base * 100) + i * Math.round(g.surcharge * 100)) return null
      ids.add(r.id)
    }
  }
  return v as unknown as StandardPricing
}
