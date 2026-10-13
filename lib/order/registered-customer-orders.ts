type JsonRecord = Record<string, unknown>

export function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export type CustomerOrderSummary = {
  bulk_eligible?: boolean
  closed_at?: string | null
  id: string
  order_reference: string
  service_display_name: string
  branch_name: string
  status: string
  total_amount: number | string
  total_pages: number
  printable_pages?: number | null
  blank_pages?: number | null
  created_at: string
  earliest_ready_at: string | null
}

export function parseCustomerOrders(value: unknown): CustomerOrderSummary[] | null {
  if (!Array.isArray(value)) return null
  const rows: CustomerOrderSummary[] = []
  for (const row of value) {
    if (!isRecord(row) || typeof row.id !== 'string' || typeof row.order_reference !== 'string' || typeof row.service_display_name !== 'string' || typeof row.branch_name !== 'string' || row.branch_name.trim() === '' || typeof row.status !== 'string' || typeof row.created_at !== 'string') return null
    if (('bulk_eligible' in row && typeof row.bulk_eligible !== 'boolean') || ('closed_at' in row && !isNullableString(row.closed_at))) return null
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
  paper_size: string | null
  paper_stock_display_name: string | null
  total_pages: number | null
  printable_pages: number | null
  blank_pages: number | null
  total_amount: number | string
  created_at: string
  confirmed_at: string | null
  processing_started_at: string | null
  ready_at: string | null
  completed_at: string | null
  estimate: null | { status: string; earliest_ready_at: string | null; latest_ready_at: string | null; unavailable_reason: string | null }
  files: Array<{ id: string; original_file_name: string; page_count: number | null; created_at: string }>
  history: Array<{ from_status: string | null; to_status: string; changed_at: string; reason: string | null }>
  cost_items: unknown[]
  page_analyses: Array<{
    file_id: string
    file_sequence: number
    page_number: number
    tier_code: string | null
    tier_name: string | null
    black_coverage_pct: number
    colored_coverage_pct?: number
    colored_pricing_coverage_pct?: number
    analysis_payload: {
      algorithm_version?: string
      is_blank?: boolean
      commercial_coverage_pct?: number
      colored_coverage_pct?: number
      colored_pricing_coverage_pct?: number
      visual_content_state?: string
      visual_content_union_pct?: number
      visual_only?: boolean
      logo_state?: string
      page_classification?: 'BLANK' | 'SCANNED' | 'MONOCHROME' | 'ACTUAL_COLOR'
      pricing_family?: 'blank' | 'scanned' | 'bw' | 'colored'
      commercial_pricing_mode?: 'blank' | 'bw_text' | 'colored_visual'
      commercial_pricing_family?: 'blank' | 'bw' | 'colored'
    }
  }>
  finishing_items: unknown[]
  photo_configuration: null | {
    mode: 'package' | 'loose_print'
    option_name: string
    dimensions: string
    sets_or_pieces: number
    quantity_label: 'Sets' | 'Pieces'
    components: Array<{ size_code: string; display_name: string; quantity: number; total_quantity: number }>
    total_physical_pieces: number
    material_display_name: string
    white_background_required: boolean
    selected_add_ons: Array<'with_name' | 'formal_attire' | 'toga'>
    name_to_display: string | null
  }
  tarpaulin_configuration: null | import('./registered-customer-tarpaulin').TarpaulinInstructions
}

export function parseCustomerOrderDetail(value: unknown): CustomerOrderDetail | null {
  if (!isRecord(value) || typeof value.id !== 'string' || typeof value.order_reference !== 'string' || typeof value.status !== 'string' || typeof value.service_code !== 'string' || typeof value.service_display_name !== 'string' || typeof value.branch_name !== 'string' || value.branch_name.trim() === '' || typeof value.quantity !== 'number' || !Number.isSafeInteger(value.quantity) || !isNullableString(value.paper_size) || !isNullableString(value.paper_stock_display_name) || !isNullablePageCount(value.total_pages) || !isNullablePageCount(value.printable_pages) || !isNullablePageCount(value.blank_pages) || (typeof value.total_amount !== 'number' && typeof value.total_amount !== 'string') || typeof value.created_at !== 'string' || !isNullableString(value.confirmed_at) || !isNullableString(value.processing_started_at) || !isNullableString(value.ready_at) || !isNullableString(value.completed_at) || !Array.isArray(value.files) || !Array.isArray(value.history) || !Array.isArray(value.cost_items) || !Array.isArray(value.page_analyses) || !Array.isArray(value.finishing_items)) return null

  const isPhoto = value.service_code === 'photo_print'
  const isTarpaulin = value.service_code === 'tarpaulin_printing'
  if (isPhoto ? (value.paper_size !== null || value.total_pages !== null) : isTarpaulin ? (value.paper_size !== null || value.total_pages !== 1) : (typeof value.paper_size !== 'string' || typeof value.total_pages !== 'number')) return null
  const rawPhotoConfiguration = value.photo_configuration ?? null
  const photoConfiguration = parsePhotoOrderConfiguration(rawPhotoConfiguration)
  if ((isPhoto && !photoConfiguration) || (!isPhoto && rawPhotoConfiguration !== null)) return null
  const rawTarpaulinConfiguration = value.tarpaulin_configuration ?? null
  const tarpaulinConfiguration = isTarpaulin ? parseTarpaulinOrderConfiguration(rawTarpaulinConfiguration) : null
  if ((isTarpaulin && !tarpaulinConfiguration) || (!isTarpaulin && rawTarpaulinConfiguration !== null)) return null

  const estimate = parseOrderEstimate(value.estimate)
  if (estimate === undefined) return null
  const files = value.files.map(parseOrderFile)
  const history = value.history.map(parseOrderHistory)
  const pageAnalyses = value.page_analyses.map(parseOrderPageAnalysis)
  if (files.some((file) => file === null) || history.some((entry) => entry === null) || pageAnalyses.some((page) => page === null)) return null

  return {
    id: value.id,
    order_reference: value.order_reference,
    status: value.status,
    service_code: value.service_code,
    service_display_name: value.service_display_name,
    branch_name: value.branch_name,
    quantity: value.quantity,
    paper_size: value.paper_size,
    paper_stock_display_name: value.paper_stock_display_name,
    total_pages: value.total_pages,
    printable_pages: value.printable_pages,
    blank_pages: value.blank_pages,
    total_amount: value.total_amount,
    created_at: value.created_at,
    confirmed_at: value.confirmed_at,
    processing_started_at: value.processing_started_at,
    ready_at: value.ready_at,
    completed_at: value.completed_at,
    estimate,
    files: files.filter((file): file is NonNullable<typeof file> => file !== null),
    history: history.filter((entry): entry is NonNullable<typeof entry> => entry !== null),
    cost_items: value.cost_items,
    page_analyses: pageAnalyses.filter((page): page is NonNullable<typeof page> => page !== null),
    finishing_items: value.finishing_items,
    photo_configuration: photoConfiguration,
    tarpaulin_configuration: tarpaulinConfiguration,
  }
}

function parseTarpaulinOrderConfiguration(value: unknown): CustomerOrderDetail['tarpaulin_configuration'] {
  if (!isRecord(value) || typeof value.requested_width_ft !== 'number' || typeof value.requested_height_ft !== 'number' ||
    typeof value.area_sq_ft !== 'number' || typeof value.perimeter_ft !== 'number' || typeof value.material_name_snapshot !== 'string' ||
    typeof value.quantity !== 'number' || typeof value.orientation !== 'string' || typeof value.eyelets !== 'string' ||
    typeof value.eyelet_installed_units !== 'number' || typeof value.eyelet_chargeable_units !== 'number' ||
    typeof value.hemming_units !== 'number' || typeof value.layout_design !== 'boolean' || typeof value.recommended_resolution_dpi !== 'number' ||
    !Array.isArray(value.selected_add_ons) || !value.selected_add_ons.every((item) => typeof item === 'string')) return null
  return value as unknown as NonNullable<CustomerOrderDetail['tarpaulin_configuration']>
}

function isNullableString(value: unknown): value is string | null {
  return value === null || typeof value === 'string'
}

function isNullablePageCount(value: unknown): value is number | null {
  return value === null || (typeof value === 'number' && Number.isSafeInteger(value) && value >= 0)
}

function parseOrderEstimate(value: unknown): CustomerOrderDetail['estimate'] | undefined {
  if (value === null) return null
  if (!isRecord(value) || typeof value.status !== 'string' || !isNullableString(value.earliest_ready_at) || !isNullableString(value.latest_ready_at) || !isNullableString(value.unavailable_reason)) return undefined
  return { status: value.status, earliest_ready_at: value.earliest_ready_at, latest_ready_at: value.latest_ready_at, unavailable_reason: value.unavailable_reason }
}

function parseOrderFile(value: unknown): CustomerOrderDetail['files'][number] | null {
  if (!isRecord(value) || typeof value.id !== 'string' || typeof value.original_file_name !== 'string' || !isNullablePageCount(value.page_count) || typeof value.created_at !== 'string') return null
  return { id: value.id, original_file_name: value.original_file_name, page_count: value.page_count, created_at: value.created_at }
}

function parsePhotoOrderConfiguration(value: unknown): CustomerOrderDetail['photo_configuration'] {
  if (!isRecord(value) || (value.mode !== 'package' && value.mode !== 'loose_print') || typeof value.option_name !== 'string' || typeof value.dimensions !== 'string' || !Number.isSafeInteger(value.sets_or_pieces) || (value.quantity_label !== 'Sets' && value.quantity_label !== 'Pieces') || !Array.isArray(value.components) || !Number.isSafeInteger(value.total_physical_pieces) || typeof value.material_display_name !== 'string' || typeof value.white_background_required !== 'boolean' || !Array.isArray(value.selected_add_ons) || !value.selected_add_ons.every((item) => item === 'with_name' || item === 'formal_attire' || item === 'toga') || !isNullableString(value.name_to_display)) return null
  return value as unknown as NonNullable<CustomerOrderDetail['photo_configuration']>
}

function parseOrderHistory(value: unknown): CustomerOrderDetail['history'][number] | null {
  if (!isRecord(value) || !isNullableString(value.from_status) || typeof value.to_status !== 'string' || typeof value.changed_at !== 'string' || !isNullableString(value.reason)) return null
  return { from_status: value.from_status, to_status: value.to_status, changed_at: value.changed_at, reason: value.reason }
}

function parseOrderPageAnalysis(value: unknown): CustomerOrderDetail['page_analyses'][number] | null {
  if (!isRecord(value) || typeof value.file_id !== 'string' || typeof value.file_sequence !== 'number' || !Number.isSafeInteger(value.file_sequence) || typeof value.page_number !== 'number' || !Number.isSafeInteger(value.page_number) || !isNullableString(value.tier_code) || !isNullableString(value.tier_name) || typeof value.black_coverage_pct !== 'number' || (value.colored_coverage_pct !== undefined && typeof value.colored_coverage_pct !== 'number') || (value.colored_pricing_coverage_pct !== undefined && typeof value.colored_pricing_coverage_pct !== 'number') || !isRecord(value.analysis_payload)) return null
  const payload = value.analysis_payload
  const classification = payload.page_classification
  const pricingFamily = payload.pricing_family
  const mode=payload.commercial_pricing_mode, family=payload.commercial_pricing_family
  if (typeof payload.algorithm_version==='string' && payload.algorithm_version.startsWith('colored-printable-color-')
    && !['colored-printable-color-v1','colored-printable-color-v2','colored-printable-color-v3','colored-printable-color-v4','colored-printable-color-v5','colored-printable-color-v6','colored-printable-color-v7','colored-printable-color-v8'].includes(payload.algorithm_version)) return null
  if (payload.algorithm_version==='colored-printable-color-v7' || payload.algorithm_version==='colored-printable-color-v8') {
    const coverage=payload.colored_pricing_coverage_pct ?? value.colored_pricing_coverage_pct
    if(typeof coverage!=='number' || !Number.isFinite(coverage) || coverage<0 || coverage>100
      || !['blank','bw_text','colored_visual'].includes(String(mode))
      || family!==(mode==='blank'?'blank':mode==='bw_text'?'bw':'colored')
      || (mode==='blank')!==(payload.is_blank===true) || (mode==='bw_text' && (classification!=='MONOCHROME' || coverage!==0))) return null
  }
  if (classification !== undefined && classification !== 'BLANK' && classification !== 'SCANNED' && classification !== 'MONOCHROME' && classification !== 'ACTUAL_COLOR') return null
  if (pricingFamily !== undefined && pricingFamily !== 'blank' && pricingFamily !== 'scanned' && pricingFamily !== 'bw' && pricingFamily !== 'colored') return null
  return {
    file_id: value.file_id,
    file_sequence: value.file_sequence,
    page_number: value.page_number,
    tier_code: value.tier_code,
    tier_name: value.tier_name,
    black_coverage_pct: value.black_coverage_pct,
    colored_coverage_pct: value.colored_coverage_pct,
    colored_pricing_coverage_pct: value.colored_pricing_coverage_pct,
    analysis_payload: {
      algorithm_version: typeof payload.algorithm_version === 'string' ? payload.algorithm_version : undefined,
      is_blank: typeof payload.is_blank === 'boolean' ? payload.is_blank : undefined,
      commercial_coverage_pct: typeof payload.commercial_coverage_pct === 'number' ? payload.commercial_coverage_pct : undefined,
      colored_coverage_pct: typeof payload.colored_coverage_pct === 'number' ? payload.colored_coverage_pct : typeof value.colored_coverage_pct === 'number' ? value.colored_coverage_pct : undefined,
      colored_pricing_coverage_pct: typeof payload.colored_pricing_coverage_pct === 'number' ? payload.colored_pricing_coverage_pct : typeof value.colored_pricing_coverage_pct === 'number' ? value.colored_pricing_coverage_pct : undefined,
      visual_content_state: typeof payload.visual_content_state === 'string' ? payload.visual_content_state : undefined,
      visual_content_union_pct: typeof payload.visual_content_union_pct === 'number' ? payload.visual_content_union_pct : undefined,
      visual_only: typeof payload.visual_only === 'boolean' ? payload.visual_only : undefined,
      logo_state: typeof payload.logo_state === 'string' ? payload.logo_state : undefined,
      commercial_pricing_mode: ['blank','bw_text','colored_visual'].includes(String(mode)) ? mode as 'blank'|'bw_text'|'colored_visual' : undefined,
      commercial_pricing_family: ['blank','bw','colored'].includes(String(family)) ? family as 'blank'|'bw'|'colored' : undefined,
      page_classification: classification,
      pricing_family: pricingFamily,
    },
  }
}

export function readableOrderStatus(status: string) {
  return status.split('_').map((part) => part.charAt(0).toUpperCase() + part.slice(1)).join(' ')
}
