import { parseFinishingAvailability, type FinishingAvailability, type PhysicalFinishingCode } from './finishing-semantics'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

type JsonRecord = Record<string, unknown>

function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function money(value: unknown) {
  if (typeof value === 'number' && Number.isFinite(value) && value >= 0) return value
  if (typeof value === 'string' && /^\d+(?:\.\d{1,4})?$/.test(value)) return Number(value)
  return null
}

export type BwPaperSize = 'short' | 'a4' | 'long'
export type BwFinishingCode = 'none' | 'staple' | 'folder' | 'lamination' | PhysicalFinishingCode

export type BwPrintConfiguration = {
  submission_id: string
  service_code: 'bw_print'
  paper_size: BwPaperSize | null
  quantity: number
  finishing_availability: FinishingAvailability[] | null
  finishing_items: Array<{
    finishing_code: Exclude<BwFinishingCode, 'none'>
    quantity: number
    target_file_id: string | null
    target_page_number: number | null
  }>
  files: Array<{
    id: string
    file_sequence: number
    original_file_name: string
    page_count: number
  }>
}

export function isBwPaperSize(value: unknown): value is BwPaperSize {
  return value === 'short' || value === 'a4' || value === 'long'
}

export function parseBwPrintConfiguration(value: unknown): BwPrintConfiguration | null {
  if (!isRecord(value) || !uuidPattern.test(String(value.submission_id)) || value.service_code !== 'bw_print') return null
  if (value.paper_size !== null && !isBwPaperSize(value.paper_size)) return null
  if (!Number.isSafeInteger(value.quantity) || Number(value.quantity) <= 0 || !Array.isArray(value.finishing_items) || !Array.isArray(value.files)) return null
  const availability = Object.hasOwn(value, 'finishing_availability') ? parseFinishingAvailability(value.finishing_availability) : null
  if (Object.hasOwn(value, 'finishing_availability') && availability === null) return null
  const finishingItems = value.finishing_items.map((item) => {
    if (!isRecord(item) || !['staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short'].includes(String(item.finishing_code)) || !Number.isSafeInteger(item.quantity) || Number(item.quantity) <= 0) return null
    if (item.target_file_id !== null && (typeof item.target_file_id !== 'string' || !uuidPattern.test(item.target_file_id))) return null
    if (item.target_page_number !== null && (!Number.isSafeInteger(item.target_page_number) || Number(item.target_page_number) <= 0)) return null
    return item as BwPrintConfiguration['finishing_items'][number]
  })
  const files = value.files.map((file) => {
    if (!isRecord(file) || !uuidPattern.test(String(file.id)) || !Number.isSafeInteger(file.file_sequence) || typeof file.original_file_name !== 'string' || !Number.isSafeInteger(file.page_count) || Number(file.page_count) <= 0) return null
    return file as BwPrintConfiguration['files'][number]
  })
  if (finishingItems.some((item) => !item) || files.some((file) => !file)) return null
  return { ...value, finishing_availability: availability, finishing_items: finishingItems, files } as BwPrintConfiguration
}

export type BwAnalysisResults = {
  submission_id: string
  service_code: 'bw_print'
  files: Array<{
    file_id: string
    file_sequence: number
    original_file_name: string
    validation_status: string
    analysis: null | {
      status: string
      total_pages: number | null
      pages: Array<{
        page_number: number
        tier_code_snapshot: string
        tier_name_snapshot: string
        has_graphic: boolean
        black_coverage_pct: number
        is_blank: boolean
        commercial_coverage_pct: number
        visual_content_state: 'DETECTED' | 'NOT_DETECTED' | 'UNCERTAIN'
        visual_content_union_pct: number
        visual_only: boolean
        logo_state: 'DETECTED' | 'NOT_DETECTED' | 'UNCERTAIN'
      }>
    }
  }>
}

export function parseBwAnalysisResults(value: unknown): BwAnalysisResults | null {
  if (!isRecord(value) || !uuidPattern.test(String(value.submission_id)) || value.service_code !== 'bw_print' || !Array.isArray(value.files)) return null
  for (const file of value.files) {
    if (!isRecord(file) || !uuidPattern.test(String(file.file_id)) || typeof file.original_file_name !== 'string') return null
    if (file.analysis !== null) {
      if (!isRecord(file.analysis) || !Array.isArray(file.analysis.pages)) return null
      for (const page of file.analysis.pages) {
        if (!isRecord(page) || !Number.isSafeInteger(page.page_number) || typeof page.tier_code_snapshot !== 'string' || typeof page.tier_name_snapshot !== 'string' || typeof page.has_graphic !== 'boolean' || typeof page.black_coverage_pct !== 'number' || typeof page.is_blank !== 'boolean' || typeof page.commercial_coverage_pct !== 'number' || typeof page.visual_content_union_pct !== 'number' || typeof page.visual_only !== 'boolean' || !['DETECTED', 'NOT_DETECTED', 'UNCERTAIN'].includes(String(page.visual_content_state)) || !['DETECTED', 'NOT_DETECTED', 'UNCERTAIN'].includes(String(page.logo_state))) return null
      }
    }
  }
  return value as unknown as BwAnalysisResults
}

export type BwCostPreview = {
  submission_id: string
  status: 'draft' | 'payment_pending'
  is_locked: boolean
  branch: { id: string; name: string; address: string }
  service: { code: 'bw_print'; display_name: string }
  paper_size: BwPaperSize
  quantity: number
  total_pages: number
  uses_provisional_configuration: boolean
  files: Array<{ id: string; file_sequence: number; original_file_name: string; mime_type: string; page_count: number; has_preview: boolean }>
  finishing_items: BwPrintConfiguration['finishing_items']
  cost_items: Array<{ id: number; item_type: string; description: string; quantity: number; unit_amount: number; line_amount: number; is_provisional_snapshot: boolean; metadata: JsonRecord }>
  subtotal_amount: number
  finishing_amount: number
  total_amount: number
  calculation_snapshot: JsonRecord
}

export function parseBwCostPreview(value: unknown): BwCostPreview | null {
  if (!isRecord(value) || !uuidPattern.test(String(value.submission_id)) || (value.status !== 'draft' && value.status !== 'payment_pending') || typeof value.is_locked !== 'boolean') return null
  if (!isRecord(value.service) || value.service.code !== 'bw_print' || !isRecord(value.branch) || !isBwPaperSize(value.paper_size)) return null
  if (!Number.isSafeInteger(value.quantity) || Number(value.quantity) <= 0 || !Number.isSafeInteger(value.total_pages) || Number(value.total_pages) <= 0 || !Array.isArray(value.files) || !Array.isArray(value.finishing_items) || !Array.isArray(value.cost_items) || !isRecord(value.calculation_snapshot)) return null
  const subtotal = money(value.subtotal_amount)
  const finishing = money(value.finishing_amount)
  const total = money(value.total_amount)
  if (subtotal === null || finishing === null || total === null) return null
  const items = value.cost_items.map((item) => {
    if (!isRecord(item) || !Number.isSafeInteger(item.id) || typeof item.description !== 'string' || typeof item.item_type !== 'string' || typeof item.is_provisional_snapshot !== 'boolean' || !isRecord(item.metadata)) return null
    const quantity = money(item.quantity); const unit = money(item.unit_amount); const line = money(item.line_amount)
    return quantity === null || unit === null || line === null ? null : { ...item, quantity, unit_amount: unit, line_amount: line }
  })
  if (items.some((item) => !item)) return null
  return { ...value, subtotal_amount: subtotal, finishing_amount: finishing, total_amount: total, cost_items: items } as BwCostPreview
}

export function selectedFinishing(configuration: BwPrintConfiguration): BwFinishingCode {
  return configuration.finishing_items[0]?.finishing_code ?? 'none'
}
