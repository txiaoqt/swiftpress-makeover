export type TarpaulinSelection = {
  size_id: string; material_id: string; landscape: boolean; quantity: number
  eyelets: 'four_corner_eyelets' | 'perimeter_eyelets'; hemming: boolean; layout_design: boolean
  layout_design_instructions?: string | null
}
export const tarpaulinOrientationLabels = {
  portrait: 'Portrait · short side wide',
  landscape: 'Landscape · long side wide',
} as const
export type TarpaulinCatalog = {
  submission_id: string; quantity: number; draft: TarpaulinSelection | null
  settings: { maximum_quantity: number; recommended_resolution_dpi: number; is_provisional: boolean }
  sizes: Array<{ id: string; display_label: string; short_side_ft: number; long_side_ft: number }>
  materials: Array<{ id: string; display_name: string; is_default: boolean; is_provisional: boolean }>
  rates: Array<{ size_id: string; material_id: string; amount: number }>
  addons: Array<{ code: string; display_name: string; is_default: boolean; amount: number }>
}
export type TarpaulinInstructions = {
  requested_width_ft: number; requested_height_ft: number; area_sq_ft: number; perimeter_ft: number
  material_name_snapshot: string; quantity: number; orientation: string
  eyelets: string; eyelet_installed_units: number; eyelet_chargeable_units: number; hemming_units: number
  layout_design_instructions?: string | null
  layout_design: boolean; recommended_resolution_dpi: number; selected_add_ons: string[]
}
export type TarpaulinCost = {
  submission_id: string; status: 'draft' | 'payment_pending'; is_locked: boolean
  service: { code: 'tarpaulin_printing'; display_name: string }; branch: { id: string; name: string; address: string }
  configuration: TarpaulinInstructions
  files: Array<{ file_id: string; original_file_name: string; extension: string; canonical_mime_type: string; canonical_sha256_hex: string }>
  production_window: { minimum_seconds: number; maximum_seconds: number; status: string; unavailable_reason: string | null }
  cost_items: Array<{ id: number; description: string; quantity: number; unit_amount: number; line_amount: number }>
  total_amount: number; subtotal_amount: number; addon_amount: number; uses_provisional_configuration: boolean
}
export type TarpaulinArtwork = {
  order_id: string; file_id: string; original_file_name: string; configuration: TarpaulinInstructions
  source_mime_type: 'application/pdf' | 'image/png' | 'image/jpeg'
  version: number; revision_file_name: string | null; revision_mime_type: string | null
  revision_sha256_hex: string | null; uploaded_at: string | null; approved_at: string | null
  changes_requested_at: string | null; change_request: string | null; production_ready: boolean
}
export type TarpaulinQueueRow = {
  id: string; order_reference: string; customer_name: string; status: string; position: number | null
  artwork: TarpaulinArtwork
  estimate: { status: string; earliest_ready_at: string | null; latest_ready_at: string | null; unavailable_reason: string | null }
  inventory: Array<{ code: string; required_units: number; available_units: number; sufficient: boolean }>
}
export const tarpaulinUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export const tarpaulinSha = /^[0-9a-f]{64}$/
function record(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}
function numbers(value: Record<string, unknown>, fields: string[]) {
  return fields.every((key) => typeof value[key] === 'number' && Number.isFinite(value[key]) && Number(value[key]) >= 0)
}
function optionalInstructions(value: unknown) {
  return value === undefined || value === null || typeof value === 'string'
}
function instructions(value: unknown): value is TarpaulinInstructions {
  return record(value) && numbers(value, ['requested_width_ft', 'requested_height_ft', 'area_sq_ft', 'perimeter_ft', 'quantity', 'eyelet_installed_units', 'eyelet_chargeable_units', 'hemming_units', 'recommended_resolution_dpi']) &&
    typeof value.material_name_snapshot === 'string' && typeof value.orientation === 'string' && typeof value.eyelets === 'string' &&
    typeof value.layout_design === 'boolean' && optionalInstructions(value.layout_design_instructions) && Array.isArray(value.selected_add_ons) && value.selected_add_ons.every((v) => typeof v === 'string')
}
export function parseTarpaulinCatalog(value: unknown): TarpaulinCatalog | null {
  if (!record(value) || typeof value.submission_id !== 'string' || !tarpaulinUuid.test(value.submission_id) || !record(value.settings) ||
    !numbers(value.settings, ['maximum_quantity', 'recommended_resolution_dpi']) || !Array.isArray(value.sizes) || !Array.isArray(value.materials) || !Array.isArray(value.rates) || !Array.isArray(value.addons)) return null
  if (!value.sizes.every((v) => record(v) && typeof v.id === 'string' && typeof v.display_label === 'string' && numbers(v, ['short_side_ft', 'long_side_ft'])) ||
    !value.materials.every((v) => record(v) && typeof v.id === 'string' && typeof v.display_name === 'string' && typeof v.is_default === 'boolean') ||
    !value.rates.every((v) => record(v) && typeof v.size_id === 'string' && typeof v.material_id === 'string' && numbers(v, ['amount'])) ||
    !value.addons.every((v) => record(v) && typeof v.code === 'string' && typeof v.display_name === 'string' && numbers(v, ['amount']))) return null
  if (record(value.draft) && !optionalInstructions(value.draft.layout_design_instructions)) return null
  return value as unknown as TarpaulinCatalog
}
export function parseTarpaulinCost(value: unknown): TarpaulinCost | null {
  if (!record(value) || typeof value.submission_id !== 'string' || !tarpaulinUuid.test(value.submission_id) ||
    !['draft', 'payment_pending'].includes(String(value.status)) || typeof value.is_locked !== 'boolean' ||
    !record(value.service) || value.service.code !== 'tarpaulin_printing' || !record(value.branch) || typeof value.branch.name !== 'string' ||
    !instructions(value.configuration) || !record(value.production_window) || !numbers(value.production_window, ['minimum_seconds', 'maximum_seconds']) ||
    !numbers(value, ['total_amount', 'subtotal_amount', 'addon_amount']) || !Array.isArray(value.files) || value.files.length !== 1 ||
    !value.files.every((f) => record(f) && typeof f.file_id === 'string' && tarpaulinUuid.test(f.file_id) && typeof f.original_file_name === 'string' && typeof f.extension === 'string' &&
      ['application/pdf', 'image/png', 'image/jpeg'].includes(String(f.canonical_mime_type)) && typeof f.canonical_sha256_hex === 'string' && tarpaulinSha.test(f.canonical_sha256_hex)) ||
    !Array.isArray(value.cost_items) || !value.cost_items.every((i) => record(i) && typeof i.description === 'string' && numbers(i, ['id', 'quantity', 'unit_amount', 'line_amount']))) return null
  return value as unknown as TarpaulinCost
}
export function parseTarpaulinArtwork(value: unknown): TarpaulinArtwork | null {
  if (!record(value) || typeof value.order_id !== 'string' || typeof value.file_id !== 'string' || !tarpaulinUuid.test(value.order_id) || !tarpaulinUuid.test(value.file_id) ||
    typeof value.original_file_name !== 'string' || !['application/pdf', 'image/png', 'image/jpeg'].includes(String(value.source_mime_type)) || !instructions(value.configuration) || !Number.isSafeInteger(value.version) || Number(value.version) < 0 || typeof value.production_ready !== 'boolean') return null
  if (Number(value.version) > 0 && (typeof value.revision_sha256_hex !== 'string' || !tarpaulinSha.test(value.revision_sha256_hex) || typeof value.revision_file_name !== 'string' ||
    !['application/pdf', 'image/png', 'image/jpeg'].includes(String(value.revision_mime_type)))) return null
  if ((value.approved_at !== null && typeof value.approved_at !== 'string') ||
    (value.changes_requested_at !== null && typeof value.changes_requested_at !== 'string') ||
    (value.change_request !== null && typeof value.change_request !== 'string')) return null
  return value as unknown as TarpaulinArtwork
}
export function parseTarpaulinQueue(value: unknown): TarpaulinQueueRow[] | null {
  if (!Array.isArray(value) || !value.every((v) => record(v) && typeof v.id === 'string' && tarpaulinUuid.test(v.id) && typeof v.order_reference === 'string' &&
    typeof v.customer_name === 'string' && ['confirmed', 'processing', 'ready_for_claiming'].includes(String(v.status)) &&
    (v.status === 'confirmed' ? Number.isSafeInteger(v.position) && Number(v.position) > 0 : v.position === null) &&
    parseTarpaulinArtwork(v.artwork) && record(v.estimate) &&
    Array.isArray(v.inventory) && v.inventory.every((i) => record(i) && typeof i.code === 'string' && numbers(i, ['required_units', 'available_units']) && typeof i.sufficient === 'boolean'))) return null
  return value as TarpaulinQueueRow[]
}
export function tarpaulinRevisionUrl(artwork: TarpaulinArtwork) {
  return `/api/tarpaulin/${artwork.order_id}/revision?version=${artwork.version}&sha=${artwork.revision_sha256_hex}`
}
