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
