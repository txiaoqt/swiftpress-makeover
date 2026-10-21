export const reportSections = [
  { id: 'kpis', title: 'Key Performance Indicators', details: [] },
  { id: 'orders', title: 'Order Operations', details: [] },
  { id: 'customers', title: 'Customer Activity', details: [] },
  { id: 'revenue', title: 'Revenue & Payments', details: ['Daily Sales'] },
  { id: 'services', title: 'Service Performance', details: ['Service Detail'] },
  { id: 'resources', title: 'Resource Utilization', details: ['Inventory Movements'] },
  { id: 'inventory', title: 'Inventory Status', details: ['Inventory Status'] },
  { id: 'queue', title: 'Workload & Standard Queue', details: [] },
  { id: 'tarpaulin', title: 'Tarpaulin Production', details: [] },
  { id: 'observations', title: 'Operational Observations', details: [] },
] as const

export const reportCategories = [
  { id: 'full', title: 'Full Report' },
  { id: 'registered-sales', title: 'Registered Sales' },
  { id: 'walk-in-sales', title: 'Walk-in Sales' },
  { id: 'service', title: 'Service' },
  { id: 'branch-performance', title: 'Branch Performance' },
  { id: 'inventory-status', title: 'Inventory Status' },
  { id: 'inventory-movement', title: 'Inventory Movement' },
  { id: 'tarpaulin-production', title: 'Tarpaulin Production' },
] as const

export type ReportCategoryId = (typeof reportCategories)[number]['id']
export type ReportCategorySelection = { mode: 'full' } | { mode: 'selected'; categories: Exclude<ReportCategoryId, 'full'>[] } | { mode: 'invalid' }

export function parseReportCategories(raw: unknown): ReportCategorySelection {
  if (raw === undefined || raw === 'full') return { mode: 'full' }
  const values = typeof raw === 'string' ? [raw] : raw
  const choices = reportCategories.slice(1)
  if (!Array.isArray(values) || values.length === 0 || values.length > choices.length ||
      values.some(value => typeof value !== 'string' || !choices.some(choice => choice.id === value)) ||
      new Set(values).size !== values.length) return { mode: 'invalid' }
  return { mode: 'selected', categories: choices.filter(choice => values.includes(choice.id)).map(choice => choice.id) as Exclude<ReportCategoryId, 'full'>[] }
}

export type ReportSectionId = (typeof reportSections)[number]['id']
export type ReportSelection =
  | { mode: 'full' }
  | { mode: 'selected'; sections: ReportSectionId[] }
  | { mode: 'invalid' }

export function parseReportSelection(mode: unknown, rawSections: unknown): ReportSelection {
  if (mode === undefined && rawSections === undefined) return { mode: 'full' }
  if (mode !== 'selected') return { mode: 'invalid' }
  const values = typeof rawSections === 'string' ? [rawSections] : rawSections
  if (!Array.isArray(values) || values.length === 0 || values.length > reportSections.length ||
      values.some(value => typeof value !== 'string' || !reportSections.some(section => section.id === value)) ||
      new Set(values).size !== values.length) return { mode: 'invalid' }
  return { mode: 'selected', sections: reportSections.filter(section => values.includes(section.id)).map(section => section.id) }
}
