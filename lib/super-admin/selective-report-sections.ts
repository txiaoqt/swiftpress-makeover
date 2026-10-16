export const superAdminReportSections = [
  { id: 'introduction', title: 'Introduction and Report Purpose', appendices: [] },
  { id: 'findings', title: 'Key Findings and Management Analysis', appendices: [] },
  { id: 'operations', title: 'Enterprise Operational Performance', appendices: [] },
  { id: 'financial', title: 'Financial Performance', appendices: ['A'] },
  { id: 'services', title: 'Service Performance', appendices: ['B'] },
  { id: 'branches', title: 'Branch Performance', appendices: ['C'] },
  { id: 'inventory', title: 'Inventory & Resource Utilization', appendices: ['D', 'E'] },
  { id: 'production', title: 'Queue & Production Performance', appendices: ['F', 'G'] },
  { id: 'customers', title: 'Customer Activity', appendices: ['H'] },
  { id: 'conclusion', title: 'Conclusion', appendices: [] },
  { id: 'actions', title: 'Recommendations / Management Actions', appendices: [] },
] as const

export const superAdminReportCategories = [
  { id: 'full', title: 'Full Report' },
  { id: 'registered-sales', title: 'Registered Sales' },
  { id: 'walk-in-sales', title: 'Walk-in Sales' },
  { id: 'service', title: 'Service' },
  { id: 'branch-performance', title: 'Branch Performance' },
  { id: 'inventory-status', title: 'Inventory Status' },
  { id: 'inventory-movement', title: 'Inventory Movement' },
  { id: 'tarpaulin-production', title: 'Tarpaulin Production' },
] as const

export type SuperAdminReportCategoryId = (typeof superAdminReportCategories)[number]['id']
export type SuperAdminReportCategorySelection = { mode: 'full' } | { mode: 'selected'; categories: Exclude<SuperAdminReportCategoryId, 'full'>[] } | { mode: 'invalid' }

export function parseSuperAdminReportCategories(raw: unknown): SuperAdminReportCategorySelection {
  if (raw === undefined || raw === 'full') return { mode: 'full' }
  const values = typeof raw === 'string' ? [raw] : raw
  const choices = superAdminReportCategories.slice(1)
  if (!Array.isArray(values) || values.length === 0 || values.length > choices.length ||
      values.some(value => typeof value !== 'string' || !choices.some(choice => choice.id === value)) ||
      new Set(values).size !== values.length) return { mode: 'invalid' }
  return { mode: 'selected', categories: choices.filter(choice => values.includes(choice.id)).map(choice => choice.id) as Exclude<SuperAdminReportCategoryId, 'full'>[] }
}

export type SuperAdminReportSectionId = (typeof superAdminReportSections)[number]['id']
export type SuperAdminReportSelection =
  | { mode: 'full' }
  | { mode: 'selected'; sections: SuperAdminReportSectionId[]; appendices: string[] }
  | { mode: 'invalid' }

export function parseSuperAdminReportSelection(mode: unknown, rawSections: unknown): SuperAdminReportSelection {
  if (mode === undefined && rawSections === undefined) return { mode: 'full' }
  if (mode !== 'selected') return { mode: 'invalid' }
  const values = typeof rawSections === 'string' ? [rawSections] : rawSections
  if (!Array.isArray(values) || values.length === 0 || values.length > superAdminReportSections.length ||
      values.some(value => typeof value !== 'string' || !superAdminReportSections.some(section => section.id === value)) ||
      new Set(values).size !== values.length) return { mode: 'invalid' }
  const selected = superAdminReportSections.filter(section => values.includes(section.id))
  return { mode: 'selected', sections: selected.map(section => section.id),
    appendices: [...new Set(selected.flatMap(section => section.appendices))] }
}
