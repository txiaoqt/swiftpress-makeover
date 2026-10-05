type BwPageBaseAnalysis = {
  is_blank: boolean
  visual_only: boolean
  tier_name_snapshot: string
  commercial_coverage_pct: number
}

export function bwPageBaseAnalysisLabel(page: BwPageBaseAnalysis): string {
  if (page.is_blank) return 'Blank — no content detected'
  return `${page.tier_name_snapshot} content — ${page.commercial_coverage_pct.toFixed(2)}% detected`
}
