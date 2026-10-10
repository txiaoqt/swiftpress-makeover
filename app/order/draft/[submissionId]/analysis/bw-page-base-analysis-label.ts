type BwPageBaseAnalysis = {
  is_blank: boolean
  visual_only: boolean
  tier_name_snapshot: string
  commercial_coverage_pct: number
  algorithm_version?: string | null
  pricing_mode?: string | null
  commercial_tier_policy?: string
}

export function bwPageBaseAnalysisLabel(page: BwPageBaseAnalysis): string {
  if (page.is_blank) return 'Blank — no content detected'
  const tierName = page.commercial_tier_policy === 'bw-v9-commercial-20-35-50-v1' && page.tier_name_snapshot === 'Whole Page' ? 'Full Page' : page.tier_name_snapshot
  if (page.algorithm_version === 'bw-printable-visual-v9') {
    if (page.pricing_mode === 'visual_only') return 'No Base Page charge — Visual Coverage only'
    if (page.pricing_mode === 'base_fallback_subthreshold_image') return `${tierName} — small-image Base Page fallback (${page.commercial_coverage_pct.toFixed(2)}%)`
    if (page.pricing_mode === 'base_fallback_logo_only') return `${tierName} — logo-only Base Page fallback (${page.commercial_coverage_pct.toFixed(2)}%)`
  }
  return `${tierName} content — ${page.commercial_coverage_pct.toFixed(2)}% detected`
}

type BwVisualAnalysis = {
  algorithm_version?: string | null
  visual_surcharge_tier?: string | null
}

export function bwPageVisualAnalysisLabel(page: BwVisualAnalysis): string {
  switch (page.visual_surcharge_tier) {
    case 'QUARTER_VISUAL': return 'Quarter Visual Coverage'
    case 'MEDIUM_VISUAL': return 'Medium Visual Coverage'
    case 'WHOLE_VISUAL': return 'Whole Visual Coverage'
    default: return page.algorithm_version === 'bw-printable-visual-v9' ? '—' : '--'
  }
}

type BwLogoAnalysis = {
  logo_state: string
  visual_only: boolean
  algorithm_version?: string | null
  pricing_mode?: string | null
  logo_charge_applicable?: boolean | null
}

export function bwPageLogoAnalysisLabel(page: BwLogoAnalysis): string {
  if (page.logo_state !== 'DETECTED') return page.algorithm_version === 'bw-printable-visual-v9' ? '—' : 'No logo surcharge'
  if (page.algorithm_version !== 'bw-printable-visual-v9') {
    return page.visual_only ? 'Logo included in base price' : 'Logo surcharge applies'
  }
  if (page.logo_charge_applicable === true) return 'Logo surcharge applies'
  if (page.pricing_mode === 'base_fallback_logo_only') return 'Logo included in Base Page fallback'
  return 'Logo detected — no separate logo charge'
}
