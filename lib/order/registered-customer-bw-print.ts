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
        algorithm_version?: 'bw-printable-visual-v8' | 'bw-printable-visual-v9' | null
        commercial_tier_policy?: 'bw-v9-commercial-20-35-50-v1'
        pricing_mode?: 'blank' | 'base_only' | 'visual_only' | 'base_and_visual' | 'base_fallback_subthreshold_image' | 'base_fallback_logo_only' | null
        native_text_line_count?: number | null
        base_content_coverage_pct?: number | null
        base_charge_applicable?: boolean | null
        visual_charge_applicable?: boolean | null
        eligible_vector_content?: boolean | null
        ordinary_image_present?: boolean | null
        visual_surcharge_tier?: 'QUARTER_VISUAL' | 'MEDIUM_VISUAL' | 'WHOLE_VISUAL' | null
        logo_charge_applicable?: boolean | null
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
        if ([page.black_coverage_pct, page.commercial_coverage_pct, page.visual_content_union_pct].some(value => !Number.isFinite(value) || Number(value) < 0 || Number(value) > 100) || Number(page.page_number) <= 0) return null
        if (page.algorithm_version != null && !['bw-printable-visual-v8', 'bw-printable-visual-v9'].includes(String(page.algorithm_version))) return null
        if (page.algorithm_version === 'bw-printable-visual-v9') {
          if (!Number.isSafeInteger(page.native_text_line_count) || Number(page.native_text_line_count) < 0 || typeof page.base_content_coverage_pct !== 'number' || !Number.isFinite(page.base_content_coverage_pct) || page.base_content_coverage_pct < 0 || page.base_content_coverage_pct > 100) return null
          if (['base_charge_applicable', 'visual_charge_applicable', 'eligible_vector_content', 'ordinary_image_present', 'logo_charge_applicable'].some(key => typeof page[key] !== 'boolean')) return null
          const visualTier = page.visual_content_union_pct < 8.58 ? null : page.visual_content_union_pct < 13.30 ? 'QUARTER_VISUAL' : page.visual_content_union_pct < 19.96 ? 'MEDIUM_VISUAL' : 'WHOLE_VISUAL'
          if (page.visual_surcharge_tier !== visualTier || page.visual_charge_applicable !== (visualTier !== null) || page.visual_content_state !== (visualTier ? 'DETECTED' : 'NOT_DETECTED')) return null
          if (!['blank', 'base_only', 'visual_only', 'base_and_visual', 'base_fallback_subthreshold_image', 'base_fallback_logo_only'].includes(String(page.pricing_mode))) return null
          if (page.base_charge_applicable !== (!page.is_blank && page.pricing_mode !== 'visual_only')) return null
          if (page.logo_charge_applicable !== (!page.is_blank && !page.visual_only && page.logo_state === 'DETECTED')) return null
          if (page.visual_content_union_pct > 0 && !page.ordinary_image_present) return null
          const expectedMode = page.is_blank ? 'blank' : visualTier
            ? page.eligible_vector_content || Number(page.native_text_line_count) >= 5 ? 'base_and_visual' : 'visual_only'
            : Number(page.native_text_line_count) > 0 || page.eligible_vector_content ? 'base_only'
              : page.ordinary_image_present ? 'base_fallback_subthreshold_image'
                : page.logo_state === 'DETECTED' ? 'base_fallback_logo_only' : 'base_only'
          if (page.pricing_mode !== expectedMode) return null
          if (Object.hasOwn(page, 'commercial_tier_policy') && page.commercial_tier_policy !== 'bw-v9-commercial-20-35-50-v1') return null
          const bands = page.commercial_tier_policy === 'bw-v9-commercial-20-35-50-v1' ? [20, 35, 50] : [25, 50, 75]
          if ([page.commercial_coverage_pct, page.base_content_coverage_pct, page.visual_content_union_pct].some(value => Math.abs(Number(value) * 100 - Math.round(Number(value) * 100)) > 1e-9)) return null
          const expectedTier = page.is_blank ? 'bw_blank' : page.commercial_coverage_pct <= bands[0] ? 'bw_minimum' : page.commercial_coverage_pct <= bands[1] ? 'bw_quarter' : page.commercial_coverage_pct <= bands[2] ? 'bw_half' : 'bw_whole'
          if (page.tier_code_snapshot !== expectedTier) return null
          if (page.is_blank) {
            if (page.pricing_mode !== 'blank' || page.tier_code_snapshot !== 'bw_blank' || page.black_coverage_pct !== 0 || page.commercial_coverage_pct !== 0 || page.base_content_coverage_pct !== 0 || page.visual_content_union_pct !== 0 || page.native_text_line_count !== 0 || page.eligible_vector_content || page.ordinary_image_present || page.visual_only || page.logo_state !== 'NOT_DETECTED') return null
          } else if (visualTier) {
            const mode = page.eligible_vector_content || Number(page.native_text_line_count) >= 5 ? 'base_and_visual' : 'visual_only'
            if (page.pricing_mode !== mode) return null
          } else if (page.pricing_mode === 'blank' || page.pricing_mode === 'visual_only' || page.pricing_mode === 'base_and_visual') return null
          if (!String(page.pricing_mode).startsWith('base_fallback_') && page.commercial_coverage_pct !== page.base_content_coverage_pct) return null
        } else if (page.pricing_mode != null || Object.hasOwn(page, 'commercial_tier_policy')) return null
      }
      if (file.analysis.pages.some((page, index) => isRecord(page) && page.page_number !== index + 1)) return null
      if (file.analysis.pages.some(page => isRecord(page) && page.algorithm_version === 'bw-printable-visual-v9')) {
        if (file.analysis.pages.length !== file.analysis.total_pages || file.analysis.pages.some(page => !isRecord(page) || page.algorithm_version !== 'bw-printable-visual-v9')) return null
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
  page_cost_contract?: unknown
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
