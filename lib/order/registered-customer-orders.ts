type JsonRecord = Record<string, unknown>

export function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export type CustomerOrderSummary = {
  id: string
  order_reference: string
  service_display_name: string
  branch_name: string
  status: string
  total_amount: number | string
  total_pages: number
  created_at: string
  earliest_ready_at: string | null
}

export function parseCustomerOrders(value: unknown): CustomerOrderSummary[] | null {
  if (!Array.isArray(value)) return null
  const rows: CustomerOrderSummary[] = []
  for (const row of value) {
    if (!isRecord(row) || typeof row.id !== 'string' || typeof row.order_reference !== 'string' || typeof row.service_display_name !== 'string' || typeof row.branch_name !== 'string' || row.branch_name.trim() === '' || typeof row.status !== 'string' || typeof row.created_at !== 'string') return null
    rows.push(row as CustomerOrderSummary)
  }
  return rows
}

export type CustomerOrderDetail = {
  id: string
  order_reference: string
  status: string
  service_code: string
  service_display_name: string
  branch_name: string
  quantity: number
  paper_size: string
  total_pages: number
  total_amount: number | string
  created_at: string
  confirmed_at: string | null
  processing_started_at: string | null
  ready_at: string | null
  completed_at: string | null
  estimate: null | { status: string; earliest_ready_at: string | null; latest_ready_at: string | null; unavailable_reason: string | null }
  files: Array<{ id: string; original_file_name: string; page_count: number; created_at: string }>
  history: Array<{ from_status: string | null; to_status: string; changed_at: string; reason: string | null }>
  cost_items: unknown[]
  page_analyses: Array<{
    file_id: string
    file_sequence: number
    page_number: number
    tier_code: string
    tier_name: string
    black_coverage_pct: number
    analysis_payload: {
      is_blank?: boolean
      commercial_coverage_pct?: number
      visual_content_state?: string
      visual_content_union_pct?: number
      visual_only?: boolean
      logo_state?: string
    }
  }>
  finishing_items: unknown[]
}

export function parseCustomerOrderDetail(value: unknown): CustomerOrderDetail | null {
  if (!isRecord(value) || typeof value.id !== 'string' || typeof value.order_reference !== 'string' || typeof value.status !== 'string' || typeof value.service_code !== 'string' || typeof value.service_display_name !== 'string' || typeof value.branch_name !== 'string' || value.branch_name.trim() === '' || !Array.isArray(value.files) || !Array.isArray(value.history) || !Array.isArray(value.cost_items) || !Array.isArray(value.page_analyses) || !Array.isArray(value.finishing_items)) return null
  return value as unknown as CustomerOrderDetail
}

export function readableOrderStatus(status: string) {
  return status.split('_').map((part) => part.charAt(0).toUpperCase() + part.slice(1)).join(' ')
}
