type BwPageBaseAnalysis = {
  is_blank: boolean
  visual_only: boolean
  tier_name_snapshot: string
}

export function bwPageBaseAnalysisLabel(page: BwPageBaseAnalysis): string {
  if (page.is_blank) return 'BLANK'
  return page.visual_only ? 'Scanned/Image-only' : page.tier_name_snapshot
}
