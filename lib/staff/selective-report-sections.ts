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
