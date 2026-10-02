import 'server-only'

import { requireSuperAdmin } from '../auth/super-admin'

export type ConfigurationRow = Record<string, string | number | boolean | null | string[] | Record<string, unknown>>
export type ServiceCode = 'bw_print' | 'colored_print' | 'book_binding' | 'photo_print' | 'tarpaulin_printing'
export type PhotoCategory = 'package' | 'loose_print' | 'studio_display_only'
export type PhotoMaterial = 'glossy' | 'matte'
export type PaperSize = 'short' | 'long' | 'a4' | 'a5'
export type ConfigService = ConfigurationRow & { code: ServiceCode; display_name: string; is_active: boolean; allows_registered_orders: boolean; allows_walk_in_orders: boolean; requires_afa: boolean; maximum_files: number; maximum_file_size_bytes: number; allowed_extensions: string[]; allowed_mime_types: string[]; queue_lane: 'standard' | 'tarpaulin'; estimate_mode: 'queue_based' | 'production_window'; is_provisional: boolean; provisional_note: string | null; sort_order: number }
export type CoverageTier = ConfigurationRow & { id: string; service_code: 'bw_print' | 'colored_print'; tier_code: string; display_name: string; trigger_type: 'minimum_text' | 'graphic_presence' | 'percentage_range' | 'blank_content'; minimum_coverage_pct: number | null; maximum_coverage_pct: number | null; sort_order: number; is_active: boolean; is_provisional: boolean }
export type DocumentRate = ConfigurationRow & { id: string; service_code: 'bw_print' | 'colored_print'; paper_size: PaperSize | null; coverage_tier_id: string; amount: number; is_active: true; is_provisional: boolean }
export type BookBindingRate = ConfigurationRow & { id: string; paper_size: PaperSize; base_page_limit: number; base_amount: number; additional_block_pages: number; additional_block_amount: number; partial_block_policy: 'started_block' | 'completed_block'; title_line_threshold: number; name_count_threshold: number; cover_surcharge_amount: number; is_active: true; is_provisional: boolean }
export type PhotoOption = ConfigurationRow & { id: string; code: string; category: PhotoCategory; display_name: string; description: string | null; included_quantity: number | null; default_material: PhotoMaterial | null; configuration: Record<string, unknown>; is_orderable: boolean; is_active: boolean; is_provisional: boolean; sort_order: number }
export type PhotoRate = ConfigurationRow & { id: string; photo_option_id: string; material: PhotoMaterial | null; amount: number; is_active: true; is_provisional: boolean }
export type FinishingOption = ConfigurationRow & { code: 'staple' | 'folder' | 'lamination' | 'folder_long' | 'folder_short' | 'expanding_envelope_long' | 'expanding_envelope_short' | 'brown_envelope_long' | 'brown_envelope_short'; display_name: string; charging_basis: 'per_copy' | 'manual_quantity' | 'per_selected_piece'; is_active: boolean; sort_order: number }
export type FinishingRate = ConfigurationRow & { id: string; finishing_code: 'staple' | 'folder' | 'lamination' | 'folder_long' | 'folder_short' | 'expanding_envelope_long' | 'expanding_envelope_short' | 'brown_envelope_long' | 'brown_envelope_short'; amount: number; is_active: true; is_provisional: boolean }
export type TarpaulinSize = ConfigurationRow & { id: string; code: string; short_side_ft: number; long_side_ft: number; area_sq_ft: number; display_label: string; is_active: boolean; is_provisional: boolean; sort_order: number }
export type TarpaulinMaterial = ConfigurationRow & { id: string; code: string; display_name: string; weight_oz: number; description: string | null; inventory_item_id: string; is_default: boolean; is_active: boolean; is_provisional: boolean }
export type TarpaulinRate = ConfigurationRow & { id: string; tarpaulin_size_id: string; tarpaulin_material_id: string; amount: number; is_active: true; is_provisional: boolean; provisional_note: string | null }
export type TarpaulinAddonOption = ConfigurationRow & { code: 'four_corner_eyelets' | 'perimeter_eyelets' | 'hemming_all_sides' | 'layout_design'; display_name: string; description: string | null; charging_basis: 'included_in_base' | 'per_submission' | 'per_piece' | 'per_eyelet' | 'per_linear_foot'; is_default: boolean; is_active: boolean; is_provisional: boolean; sort_order: number }
export type TarpaulinAddonRate = ConfigurationRow & { id: string; addon_code: TarpaulinAddonOption['code']; amount: number; minimum_extra_seconds: number; maximum_extra_seconds: number; is_active: true; is_provisional: boolean }
export type GlobalEtcBaseline = ConfigurationRow & { id: string; baseline_code: string; branch_id: null; baseline_type: 'service_per_page' | 'service_setup' | 'finishing' | 'production_window'; service_code: ServiceCode | null; finishing_code: FinishingOption['code'] | null; queue_lane: 'standard' | 'tarpaulin'; calculation_mode: 'queue_based' | 'production_window'; calculation_basis: 'per_page' | 'per_piece' | 'per_order' | 'per_selected_piece' | 'production_window'; minimum_duration_seconds: number; maximum_duration_seconds: number; is_active: true; is_provisional: boolean }
export type GlobalConfiguration = {
  display_name: string
  shop_settings: ConfigurationRow & { id: 1; shop_name: string; tagline: string | null; logo_bucket: string | null; logo_object_path: string | null; show_pricing: boolean; currency_code: 'PHP'; updated_at: string }
  services: ConfigService[]
  coverage_tiers: CoverageTier[]
  document_print_rates: DocumentRate[]
  book_binding_rates: BookBindingRate[]
  photo_print_options: PhotoOption[]
  photo_print_rates: PhotoRate[]
  finishing_options: FinishingOption[]
  finishing_rates: FinishingRate[]
  tarpaulin_settings: ConfigurationRow & { id: 1; measurement_unit: 'ft'; minimum_short_side_ft: number; minimum_long_side_ft: number; maximum_short_side_ft: number; maximum_long_side_ft: number; minimum_billable_area_sq_ft: number; dimension_increment_ft: number; maximum_quantity: number; recommended_resolution_dpi: number; production_day_basis: 'calendar_days'; is_provisional: boolean; updated_at: string }
  tarpaulin_sizes: TarpaulinSize[]
  tarpaulin_materials: TarpaulinMaterial[]
  tarpaulin_rates: TarpaulinRate[]
  tarpaulin_addon_options: TarpaulinAddonOption[]
  tarpaulin_addon_rates: TarpaulinAddonRate[]
  etc_baselines: GlobalEtcBaseline[]
  provisional_summary: Record<string, number>
  provisional_counts: Record<string, number>
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const services: ServiceCode[] = ['bw_print', 'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing']
const photoCategories = ['package', 'loose_print', 'studio_display_only']
const finishingCodes = ['staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short']
const addOnCodes = ['four_corner_eyelets', 'perimeter_eyelets', 'hemming_all_sides', 'layout_design']
const paperSizes = ['short', 'long', 'a4', 'a5']
const photoMaterials = ['glossy', 'matte']
const coverageTriggers = ['minimum_text', 'graphic_presence', 'percentage_range', 'blank_content']
const bookPolicies = ['started_block', 'completed_block']
const queueLanes = ['standard', 'tarpaulin']
const estimateModes = ['queue_based', 'production_window']
const baselineTypes = ['service_per_page', 'service_setup', 'finishing', 'production_window']
const bases = ['per_page', 'per_piece', 'per_order', 'per_selected_piece', 'production_window']
const chargingBases = ['per_copy', 'manual_quantity', 'per_selected_piece']
const addonBases = ['included_in_base', 'per_submission', 'per_piece', 'per_eyelet', 'per_linear_foot']

type Validator = (value: unknown) => boolean
const object = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null && !Array.isArray(value)
const text = (value: unknown): value is string => typeof value === 'string' && value.trim().length > 0
const nullableText = (value: unknown) => value === null || typeof value === 'string'
const boolean = (value: unknown): value is boolean => typeof value === 'boolean'
const number = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value)
const nonnegative = (value: unknown) => number(value) && value >= 0
const positive = (value: unknown) => number(value) && value > 0
const integer = (value: unknown) => Number.isSafeInteger(value) && (value as number) >= 0
const identifier = (value: unknown) => typeof value === 'string' && uuid.test(value)
const timestamp = (value: unknown) => typeof value === 'string' && !Number.isNaN(Date.parse(value))
const nullableNumber = (value: unknown) => value === null || number(value)
const choice = (choices: string[]) => (value: unknown) => typeof value === 'string' && choices.includes(value)
const nullableChoice = (choices: string[]) => (value: unknown) => value === null || choice(choices)(value)
const textArray = (value: unknown) => Array.isArray(value) && value.every(text)
const jsonObject = (value: unknown) => object(value)

function validateRow(value: unknown, fields: Record<string, Validator>): value is ConfigurationRow {
  if (!object(value)) return false
  return Object.entries(fields).every(([key, check]) => check(value[key]))
}

const schema: Record<string, Record<string, Validator>> = {
  shop_settings: { id: (v) => v === 1, shop_name: text, tagline: nullableText, logo_bucket: nullableText, logo_object_path: nullableText, show_pricing: boolean, currency_code: (v) => v === 'PHP', updated_at: timestamp },
  services: { code: choice(services), display_name: text, is_active: boolean, allows_registered_orders: boolean, allows_walk_in_orders: boolean, requires_afa: boolean, maximum_files: positive, maximum_file_size_bytes: positive, allowed_extensions: textArray, allowed_mime_types: textArray, queue_lane: choice(queueLanes), estimate_mode: choice(estimateModes), is_provisional: boolean, provisional_note: nullableText, sort_order: integer },
  coverage_tiers: { id: identifier, service_code: choice(['bw_print', 'colored_print']), tier_code: text, display_name: text, trigger_type: choice(coverageTriggers), minimum_coverage_pct: nullableNumber, maximum_coverage_pct: nullableNumber, sort_order: integer, is_active: boolean, is_provisional: boolean },
  document_print_rates: { id: identifier, service_code: choice(['bw_print', 'colored_print']), paper_size: nullableChoice(paperSizes), coverage_tier_id: identifier, amount: nonnegative, is_active: (v) => v === true, is_provisional: boolean },
  book_binding_rates: { id: identifier, paper_size: choice(paperSizes), base_page_limit: positive, base_amount: positive, additional_block_pages: positive, additional_block_amount: nonnegative, partial_block_policy: choice(bookPolicies), title_line_threshold: positive, name_count_threshold: positive, cover_surcharge_amount: nonnegative, is_active: (v) => v === true, is_provisional: boolean },
  photo_print_options: { id: identifier, code: text, category: choice(photoCategories), display_name: text, description: nullableText, included_quantity: nullableNumber, default_material: nullableChoice(photoMaterials), configuration: jsonObject, is_orderable: boolean, is_active: boolean, is_provisional: boolean, sort_order: integer },
  photo_print_rates: { id: identifier, photo_option_id: identifier, material: nullableChoice(photoMaterials), amount: nonnegative, is_active: (v) => v === true, is_provisional: boolean },
  finishing_options: { code: choice(finishingCodes), display_name: text, charging_basis: choice(chargingBases), is_active: boolean, sort_order: integer },
  finishing_rates: { id: identifier, finishing_code: choice(finishingCodes), amount: nonnegative, is_active: (v) => v === true, is_provisional: boolean },
  tarpaulin_settings: { id: (v) => v === 1, measurement_unit: (v) => v === 'ft', minimum_short_side_ft: positive, minimum_long_side_ft: positive, maximum_short_side_ft: positive, maximum_long_side_ft: positive, minimum_billable_area_sq_ft: positive, dimension_increment_ft: positive, maximum_quantity: positive, recommended_resolution_dpi: positive, production_day_basis: (v) => v === 'calendar_days', is_provisional: boolean, updated_at: timestamp },
  tarpaulin_sizes: { id: identifier, code: text, short_side_ft: positive, long_side_ft: positive, area_sq_ft: positive, display_label: text, is_active: boolean, is_provisional: boolean, sort_order: integer },
  tarpaulin_materials: { id: identifier, code: text, display_name: text, weight_oz: positive, description: nullableText, inventory_item_id: identifier, is_default: boolean, is_active: boolean, is_provisional: boolean },
  tarpaulin_rates: { id: identifier, tarpaulin_size_id: identifier, tarpaulin_material_id: identifier, amount: positive, is_active: (v) => v === true, is_provisional: boolean, provisional_note: nullableText },
  tarpaulin_addon_options: { code: choice(addOnCodes), display_name: text, description: nullableText, charging_basis: choice(addonBases), is_default: boolean, is_active: boolean, is_provisional: boolean, sort_order: integer },
  tarpaulin_addon_rates: { id: identifier, addon_code: choice(addOnCodes), amount: nonnegative, minimum_extra_seconds: integer, maximum_extra_seconds: integer, is_active: (v) => v === true, is_provisional: boolean },
  etc_baselines: { id: identifier, baseline_code: text, branch_id: (v) => v === null, baseline_type: choice(baselineTypes), service_code: nullableChoice(services), finishing_code: nullableChoice(finishingCodes), queue_lane: choice(queueLanes), calculation_mode: choice(estimateModes), calculation_basis: choice(bases), minimum_duration_seconds: integer, maximum_duration_seconds: integer, is_active: (v) => v === true, is_provisional: boolean },
}

const arrays = Object.keys(schema).filter((name) => name !== 'shop_settings' && name !== 'tarpaulin_settings')
function key(row: ConfigurationRow, fields: string[]) { return fields.map((field) => String(row[field] ?? '')).join('|') }
function unique(rows: ConfigurationRow[], fields: string[]) { return new Set(rows.map((row) => key(row, fields))).size === rows.length }

function parseProjection(value: unknown): GlobalConfiguration {
  if (!object(value) || !text(value.display_name)) throw new Error('Invalid global configuration response.')
  const result: Record<string, unknown> = { display_name: value.display_name }
  for (const [name, fields] of Object.entries(schema)) {
    const input = value[name]
    if (arrays.includes(name)) {
      if (!Array.isArray(input) || !input.every((row) => validateRow(row, fields))) throw new Error(`Invalid ${name} configuration.`)
      result[name] = input
    } else {
      if (!validateRow(input, fields)) throw new Error(`Invalid ${name} configuration.`)
      result[name] = input
    }
  }
  const config = result as GlobalConfiguration
  const serviceCodes = new Set(config.services.map((row) => row.code))
  const tierById = new Map(config.coverage_tiers.map((row) => [row.id, row]))
  const photoIds = new Set(config.photo_print_options.map((row) => row.id))
  const finishing = new Set(config.finishing_options.map((row) => row.code))
  const sizes = new Map(config.tarpaulin_sizes.map((row) => [row.id, row.is_active]))
  const materials = new Map(config.tarpaulin_materials.map((row) => [row.id, row.is_active]))
  const addons = new Set(config.tarpaulin_addon_options.map((row) => row.code))
  const activeRatePairs = new Set(config.tarpaulin_rates.map((row) => key(row, ['tarpaulin_size_id', 'tarpaulin_material_id'])))
  if (config.services.length !== 5 || serviceCodes.size !== 5 || services.some((code) => !serviceCodes.has(code)) ||
      !unique(config.coverage_tiers, ['service_code', 'tier_code']) || !unique(config.document_print_rates, ['service_code', 'paper_size', 'coverage_tier_id']) ||
      !unique(config.book_binding_rates, ['paper_size']) || !unique(config.photo_print_options, ['code']) ||
      !unique(config.photo_print_rates, ['photo_option_id', 'material']) || !unique(config.finishing_options, ['code']) ||
      !unique(config.finishing_rates, ['finishing_code']) || !unique(config.tarpaulin_sizes, ['code']) ||
      !unique(config.tarpaulin_materials, ['code']) || !unique(config.tarpaulin_rates, ['tarpaulin_size_id', 'tarpaulin_material_id']) ||
      !unique(config.tarpaulin_addon_options, ['code']) || !unique(config.tarpaulin_addon_rates, ['addon_code']) ||
      config.tarpaulin_materials.filter((row) => row.is_active && row.is_default).length !== 1 ||
      config.document_print_rates.some((row) => {
        const tier = tierById.get(row.coverage_tier_id)
        return !tier || tier.service_code !== row.service_code || tier.is_active !== true ||
          (row.service_code === 'bw_print' ? row.paper_size !== null : row.paper_size === null)
      }) ||
      config.photo_print_rates.some((row) => !photoIds.has(row.photo_option_id)) ||
      config.photo_print_options.some((row) => row.category === 'studio_display_only' ? row.is_orderable !== false : row.is_orderable !== true) ||
      config.finishing_rates.some((row) => !finishing.has(row.finishing_code)) ||
      config.tarpaulin_rates.some((row) => sizes.get(row.tarpaulin_size_id) !== true || materials.get(row.tarpaulin_material_id) !== true) ||
      [...sizes].some(([sizeId, active]) => active === true && [...materials].some(([materialId, materialActive]) => materialActive === true && !activeRatePairs.has(`${sizeId}|${materialId}`))) ||
      config.tarpaulin_addon_rates.some((row) => !addons.has(row.addon_code)) ||
      config.tarpaulin_addon_options.some((row) => row.code === 'four_corner_eyelets' && (row.is_active !== true || row.is_default !== true)) ||
      config.tarpaulin_addon_options.some((row) => row.is_active === true && !config.tarpaulin_addon_rates.some((rate) => rate.addon_code === row.code)) ||
      config.finishing_options.some((row) => row.is_active === true && !config.finishing_rates.some((rate) => rate.finishing_code === row.code)) ||
      config.etc_baselines.some((row) => row.service_code !== null && !serviceCodes.has(row.service_code))) {
    throw new Error('Contradictory global configuration response.')
  }
  const counts: Record<string, number> = {}
  const currentIdentitySections = new Set(['services', 'coverage_tiers', 'photo_print_options', 'tarpaulin_sizes', 'tarpaulin_materials', 'tarpaulin_addon_options'])
  for (const name of arrays) {
    if (name === 'finishing_options') continue
    counts[name] = (config[name as keyof GlobalConfiguration] as ConfigurationRow[]).filter((row) =>
      row.is_provisional === true && (currentIdentitySections.has(name) || row.is_active === true)).length
  }
  counts.tarpaulin_settings = config.tarpaulin_settings.is_provisional ? 1 : 0
  if (!object(value.provisional_summary) || Object.entries(counts).some(([name, count]) =>
    !integer((value.provisional_summary as Record<string, unknown>)[name]) ||
    (value.provisional_summary as Record<string, unknown>)[name] !== count)) {
    throw new Error('Invalid provisional summary.')
  }
  config.provisional_summary = value.provisional_summary as Record<string, number>
  config.provisional_counts = counts
  return config
}

export async function getGlobalConfiguration(): Promise<GlobalConfiguration> {
  const { supabase } = await requireSuperAdmin()
  const { data, error } = await supabase.rpc('get_super_admin_global_configuration')
  if (error) throw new Error('Unable to load global configuration.')
  return parseProjection(data)
}
