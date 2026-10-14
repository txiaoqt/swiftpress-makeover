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

export type ColoredPaperSize = 'short' | 'a4' | 'long' | 'a5'
export type ColoredPaperStock = 'c2s_glossy_120' | 'c2s_glossy_150' | 'c2s_matte_150'
export type ColoredFinishingCode = 'none' | 'staple' | 'folder' | 'lamination' | PhysicalFinishingCode
export type ColoredPageClassification = 'BLANK' | 'SCANNED' | 'MONOCHROME' | 'ACTUAL_COLOR'

export type ColoredPrintConfiguration = {
  submission_id: string
  service_code: 'colored_print'
  paper_size: ColoredPaperSize | null
  paper_stock: ColoredPaperStock | null
  quantity: number
  finishing_availability: FinishingAvailability[] | null
  finishing_items: Array<{
    finishing_code: Exclude<ColoredFinishingCode, 'none'>
    quantity: number
    target_file_id: string | null
    target_page_number: number | null
  }>
  files: Array<{ id: string; file_sequence: number; original_file_name: string; page_count: number }>
}

export function isColoredPaperSize(value: unknown): value is ColoredPaperSize {
  return value === 'short' || value === 'a4' || value === 'long' || value === 'a5'
}

export function isColoredPaperStock(value: unknown): value is ColoredPaperStock {
  return value === 'c2s_glossy_120' || value === 'c2s_glossy_150' || value === 'c2s_matte_150'
}

export function isValidColoredStockSize(stock: ColoredPaperStock | null, size: ColoredPaperSize) {
  return stock === null ? size === 'short' || size === 'a4' || size === 'long' : size === 'a4' || size === 'a5'
}

export function parseColoredPrintConfiguration(value: unknown): ColoredPrintConfiguration | null {
  if (!isRecord(value) || !uuidPattern.test(String(value.submission_id)) || value.service_code !== 'colored_print' || (value.paper_size !== null && !isColoredPaperSize(value.paper_size)) || (value.paper_stock !== null && !isColoredPaperStock(value.paper_stock)) || (value.paper_size !== null && !isValidColoredStockSize(value.paper_stock as ColoredPaperStock | null, value.paper_size)) || !Number.isSafeInteger(value.quantity) || Number(value.quantity) <= 0 || !Array.isArray(value.finishing_items) || !Array.isArray(value.files)) return null
  const availability = Object.hasOwn(value, 'finishing_availability') ? parseFinishingAvailability(value.finishing_availability) : null
  if (Object.hasOwn(value, 'finishing_availability') && availability === null) return null
  for (const item of value.finishing_items) {
    if (!isRecord(item) || !['staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short'].includes(String(item.finishing_code)) || !Number.isSafeInteger(item.quantity) || Number(item.quantity) <= 0 || (item.target_file_id !== null && !uuidPattern.test(String(item.target_file_id))) || (item.target_page_number !== null && (!Number.isSafeInteger(item.target_page_number) || Number(item.target_page_number) <= 0))) return null
  }
  for (const file of value.files) {
    if (!isRecord(file) || !uuidPattern.test(String(file.id)) || !Number.isSafeInteger(file.file_sequence) || typeof file.original_file_name !== 'string' || !Number.isSafeInteger(file.page_count) || Number(file.page_count) <= 0) return null
  }
  return { ...value, finishing_availability: availability } as unknown as ColoredPrintConfiguration
}

export type ColoredAnalysisResults = {
  submission_id: string
  service_code: 'colored_print'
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
        tier_code_snapshot: string | null
        tier_name_snapshot: string | null
        has_graphic: boolean
        black_coverage_pct: number
        colored_pricing_coverage_pct: number
        is_blank: boolean
        page_classification: ColoredPageClassification
        commercial_coverage_pct: number
        algorithm_version?: string | null
        commercial_pricing_mode?: 'blank' | 'bw_text' | 'colored_visual' | null
        commercial_pricing_family?: 'blank' | 'bw' | 'colored' | null
        pricing_family: 'blank' | 'scanned' | 'bw' | 'colored'
      }>
    }
  }>
}

export function parseColoredAnalysisResults(value: unknown): ColoredAnalysisResults | null {
  if (!isRecord(value) || !uuidPattern.test(String(value.submission_id)) || value.service_code !== 'colored_print' || !Array.isArray(value.files)) return null
  for (const file of value.files) {
    if (!isRecord(file) || !uuidPattern.test(String(file.file_id)) || typeof file.original_file_name !== 'string') return null
    if (file.analysis !== null) {
      if (!isRecord(file.analysis) || !Array.isArray(file.analysis.pages)) return null
      for (const page of file.analysis.pages) {
        if (!isRecord(page) || !Number.isSafeInteger(page.page_number) || (page.tier_code_snapshot !== null && typeof page.tier_code_snapshot !== 'string') || (page.tier_name_snapshot !== null && typeof page.tier_name_snapshot !== 'string') || !['BLANK', 'SCANNED', 'MONOCHROME', 'ACTUAL_COLOR'].includes(String(page.page_classification)) || !['blank', 'scanned', 'bw', 'colored'].includes(String(page.pricing_family)) || typeof page.is_blank !== 'boolean' || typeof page.commercial_coverage_pct !== 'number' || typeof page.black_coverage_pct !== 'number' || typeof page.colored_pricing_coverage_pct !== 'number') return null
        if (page.algorithm_version === 'colored-printable-color-v7' || page.algorithm_version === 'colored-printable-color-v8') {
          if (![page.commercial_coverage_pct, page.black_coverage_pct, page.colored_pricing_coverage_pct].every(v => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= 100) || (page.commercial_pricing_mode === 'bw_text' && page.colored_pricing_coverage_pct !== 0) || (page.commercial_pricing_mode === 'blank' && (page.colored_pricing_coverage_pct !== 0 || page.commercial_coverage_pct !== 0))) return null
          if (!['blank', 'bw_text', 'colored_visual'].includes(String(page.commercial_pricing_mode)) || page.commercial_pricing_family !== (page.commercial_pricing_mode === 'blank' ? 'blank' : page.commercial_pricing_mode === 'bw_text' ? 'bw' : 'colored') || (page.commercial_pricing_mode === 'blank') !== page.is_blank || (page.commercial_pricing_mode === 'bw_text' && page.page_classification !== 'MONOCHROME')) return null
        } else if (page.commercial_pricing_mode != null || page.commercial_pricing_family != null) return null
        if (page.algorithm_version != null && !['colored-printable-color-v1','colored-printable-color-v2','colored-printable-color-v3','colored-printable-color-v4','colored-printable-color-v5','colored-printable-color-v6','colored-printable-color-v7','colored-printable-color-v8'].includes(String(page.algorithm_version))) return null
        if (![page.commercial_coverage_pct,page.black_coverage_pct,page.colored_pricing_coverage_pct].every(v => Number.isFinite(v) && v >= 0 && v <= 100)) return null
        if ((page.page_classification === 'BLANK') !== page.is_blank) return null
        if ((page.page_classification === 'SCANNED') !== (page.pricing_family === 'scanned')) return null
        if ((page.page_classification === 'MONOCHROME') !== (page.pricing_family === 'bw')) return null
        if ((page.page_classification === 'ACTUAL_COLOR') !== (page.pricing_family === 'colored')) return null
      }
    }
  }
  return value as unknown as ColoredAnalysisResults
}

export type ColoredCostPreview = {
  submission_id: string
  status: 'draft' | 'payment_pending'
  is_locked: boolean
  branch: { id: string; name: string; address: string }
  service: { code: 'colored_print'; display_name: string }
  paper_size: ColoredPaperSize
  paper_stock: ColoredPaperStock | null
  paper_stock_display_name: string
  quantity: number
  total_pages: number
  printable_pages: number
  blank_pages: number
  uses_provisional_configuration: boolean
  files: Array<{ id: string; file_sequence: number; original_file_name: string; mime_type: string; page_count: number; has_preview: boolean }>
  finishing_items: ColoredPrintConfiguration['finishing_items']
  cost_items: Array<{ id: number; item_type: string; description: string; quantity: number; unit_amount: number; line_amount: number; is_provisional_snapshot: boolean; metadata: JsonRecord }>
  subtotal_amount: number
  finishing_amount: number
  total_amount: number
  calculation_snapshot: JsonRecord
  page_cost_contract?: unknown
}

export function parseColoredCostPreview(value: unknown): ColoredCostPreview | null {
  if (!isRecord(value) || !uuidPattern.test(String(value.submission_id)) || (value.status !== 'draft' && value.status !== 'payment_pending') || typeof value.is_locked !== 'boolean' || !isRecord(value.service) || value.service.code !== 'colored_print' || !isRecord(value.branch) || !isColoredPaperSize(value.paper_size) || (value.paper_stock !== null && !isColoredPaperStock(value.paper_stock)) || typeof value.paper_stock_display_name !== 'string' || !isValidColoredStockSize(value.paper_stock as ColoredPaperStock | null, value.paper_size) || !Number.isSafeInteger(value.quantity) || Number(value.quantity) <= 0 || !Number.isSafeInteger(value.total_pages) || Number(value.total_pages) <= 0 || !Number.isSafeInteger(value.printable_pages) || Number(value.printable_pages) <= 0 || !Number.isSafeInteger(value.blank_pages) || Number(value.blank_pages) < 0 || !Array.isArray(value.files) || !Array.isArray(value.finishing_items) || !Array.isArray(value.cost_items) || !isRecord(value.calculation_snapshot)) return null
  const subtotal = money(value.subtotal_amount); const finishing = money(value.finishing_amount); const total = money(value.total_amount)
  if (subtotal === null || finishing === null || total === null) return null
  const costItems = value.cost_items.map((item) => {
    if (!isRecord(item) || !Number.isSafeInteger(item.id) || typeof item.description !== 'string' || typeof item.item_type !== 'string' || typeof item.is_provisional_snapshot !== 'boolean' || !isRecord(item.metadata)) return null
    const quantity = money(item.quantity); const unitAmount = money(item.unit_amount); const lineAmount = money(item.line_amount)
    return quantity === null || unitAmount === null || lineAmount === null ? null : { ...item, quantity, unit_amount: unitAmount, line_amount: lineAmount }
  })
  if (costItems.some((item) => item === null)) return null
  return { ...value, subtotal_amount: subtotal, finishing_amount: finishing, total_amount: total, cost_items: costItems } as unknown as ColoredCostPreview
}

export function coloredPageBusinessLabel(page: { page_classification: ColoredPageClassification; colored_pricing_coverage_pct: number; commercial_pricing_mode?: string | null }) {
  if (page.page_classification === 'BLANK') return 'BLANK PAGE'
  if (page.commercial_pricing_mode === 'bw_text') return 'Black text — B&W Base Pricing'
  if (page.commercial_pricing_mode !== 'colored_visual' && page.page_classification === 'MONOCHROME') return 'Monochrome — B&W Pricing'
  if (page.colored_pricing_coverage_pct <= 17.29) return 'Minimum Color'
  if (page.colored_pricing_coverage_pct <= 26.73) return 'Quarter Color'
  if (page.colored_pricing_coverage_pct <= 40.97) return 'Medium Color'
  return 'Whole Color'
}

// One Human-approved customer label for every supported policy and content state.
export function coloredPageContentLabel(page: { page_classification: ColoredPageClassification; colored_pricing_coverage_pct: number; commercial_pricing_mode?: string | null }) {
  const coverage = page.colored_pricing_coverage_pct
  if (!Number.isFinite(coverage) || coverage < 0 || coverage > 100) throw new Error('Colored coverage is invalid.')
  if (page.page_classification === 'BLANK') return 'BLANK PAGE'
  return `Colored Content Detected - ${coverage.toFixed(2)}%`
}
