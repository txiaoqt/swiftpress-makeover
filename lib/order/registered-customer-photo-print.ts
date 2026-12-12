type JsonRecord = Record<string, unknown>

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export type PhotoMode = 'package' | 'loose_print'
export type PhotoMaterial = 'glossy' | 'matte'
export type PhotoAddOnCode = 'with_name' | 'formal_attire' | 'toga'

export type PhotoOption = {
  code: string
  category: PhotoMode
  display_name: string
  description: string
  included_quantity: number | null
  default_material: PhotoMaterial | null
  configuration: {
    dimensions: string
    components: Array<{ size_code: string; display_name: string; quantity: number }>
    add_ons: Partial<Record<PhotoAddOnCode, { display_name: string; amount: number; etc_seconds: number }>>
  }
  rates: Array<{ material: PhotoMaterial | null; amount: number }>
}

export type PhotoConfiguration = {
  submission_id: string
  service_code: 'photo_print'
  photo_preferences_version?: 1
  preferences_revision?: string
  selected_option_code: string | null
  selected_material: PhotoMaterial | null
  quantity: number
  selected_add_ons: PhotoAddOnCode[]
  name_to_display: string | null
  options: PhotoOption[]
  file: null | {
    id: string
    original_file_name: string
    mime_type: string
    validation_status: 'pending' | 'valid' | 'invalid'
  }
}

export type PhotoCostPreview = {
  submission_id: string
  status: 'draft' | 'payment_pending'
  is_locked: boolean
  branch: { id: string; name: string; address: string }
  service: { code: 'photo_print'; display_name: string }
  photo_configuration: {
    mode: PhotoMode
    option_code: string
    option_name: string
    dimensions: string
    sets_or_pieces: number
    quantity_label: 'Sets' | 'Pieces'
    included_quantity_per_set: number | null
    components: Array<{ size_code: string; display_name: string; quantity: number; total_quantity: number }>
    total_physical_pieces: number
    material: PhotoMaterial
    material_display_name: string
    white_background_required: boolean
    selected_add_ons: PhotoAddOnCode[]
    name_to_display: string | null
    base_unit_amount: number
    etc_seconds: number
  }
  files: Array<{ id: string; file_sequence: number; original_file_name: string; mime_type: string }>
  cost_items: Array<{ id: number; description: string; quantity: number; unit_amount: number; line_amount: number }>
  subtotal_amount: number
  addon_amount: number
  total_amount: number
  uses_provisional_configuration: boolean
}

function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function money(value: unknown) {
  if (typeof value === 'number' && Number.isFinite(value) && value >= 0) return value
  if (typeof value === 'string' && /^\d+(?:\.\d{1,4})?$/.test(value)) return Number(value)
  return null
}

function isMode(value: unknown): value is PhotoMode {
  return value === 'package' || value === 'loose_print'
}

function isMaterial(value: unknown): value is PhotoMaterial {
  return value === 'glossy' || value === 'matte'
}

function isAddOn(value: unknown): value is PhotoAddOnCode {
  return value === 'with_name' || value === 'formal_attire' || value === 'toga'
}

export function isValidPhotoAddOnSelection(value: unknown): value is PhotoAddOnCode[] {
  if (!Array.isArray(value) || !value.every(isAddOn) || new Set(value).size !== value.length) return false
  return !(value.includes('formal_attire') && value.includes('toga'))
}

function parseOption(value: unknown): PhotoOption | null {
  if (!isRecord(value) || typeof value.code !== 'string' || !isMode(value.category) ||
      typeof value.display_name !== 'string' || typeof value.description !== 'string' ||
      (value.included_quantity !== null && (!Number.isSafeInteger(value.included_quantity) || Number(value.included_quantity) <= 0)) ||
      (value.default_material !== null && !isMaterial(value.default_material)) ||
      !isRecord(value.configuration) || !Array.isArray(value.rates)) return null

  const dimensions = value.configuration.dimensions
  const rawComponents = value.configuration.components ?? []
  const rawAddOns = value.configuration.add_ons ?? {}
  if (typeof dimensions !== 'string' || !Array.isArray(rawComponents) || !isRecord(rawAddOns)) return null
  const components: PhotoOption['configuration']['components'] = []
  for (const component of rawComponents) {
    if (!isRecord(component) || typeof component.size_code !== 'string' || typeof component.display_name !== 'string' || !Number.isSafeInteger(component.quantity) || Number(component.quantity) <= 0) return null
    components.push({ size_code: component.size_code, display_name: component.display_name, quantity: Number(component.quantity) })
  }
  const addOns: PhotoOption['configuration']['add_ons'] = {}
  for (const code of ['with_name', 'formal_attire', 'toga'] as const) {
    const addOn = rawAddOns[code]
    if (addOn === undefined) continue
    if (!isRecord(addOn) || typeof addOn.display_name !== 'string' || money(addOn.amount) === null || !Number.isSafeInteger(addOn.etc_seconds)) return null
    addOns[code] = { display_name: addOn.display_name, amount: Number(addOn.amount), etc_seconds: Number(addOn.etc_seconds) }
  }
  if (value.category === 'package' && (addOns.with_name === undefined || addOns.formal_attire === undefined || addOns.toga === undefined)) return null
  const rates: PhotoOption['rates'] = []
  for (const rate of value.rates) {
    if (!isRecord(rate) || (rate.material !== null && !isMaterial(rate.material)) || money(rate.amount) === null) return null
    rates.push({ material: rate.material, amount: Number(rate.amount) })
  }
  return {
    code: value.code, category: value.category, display_name: value.display_name,
    description: value.description, included_quantity: value.included_quantity === null ? null : Number(value.included_quantity),
    default_material: value.default_material, configuration: { dimensions, components, add_ons: addOns }, rates,
  }
}

export function parsePhotoConfiguration(value: unknown): PhotoConfiguration | null {
  if (!isRecord(value) || typeof value.submission_id !== 'string' || !uuidPattern.test(value.submission_id) ||
      value.service_code !== 'photo_print' || (value.selected_option_code !== null && typeof value.selected_option_code !== 'string') ||
      (value.selected_material !== null && !isMaterial(value.selected_material)) || !Number.isSafeInteger(value.quantity) ||
      Number(value.quantity) < 1 || !isValidPhotoAddOnSelection(value.selected_add_ons) ||
      (value.name_to_display !== null && typeof value.name_to_display !== 'string') || !Array.isArray(value.options)) return null
  const options = value.options.map(parseOption)
  if (options.some((option) => option === null)) return null
  if ((value.photo_preferences_version !== undefined || value.preferences_revision !== undefined) &&
      (value.photo_preferences_version !== 1 || typeof value.preferences_revision !== 'string' || !/^[0-9a-f]{32}$/.test(value.preferences_revision))) return null
  let file: PhotoConfiguration['file'] = null
  if (value.file !== null) {
    if (!isRecord(value.file) || typeof value.file.id !== 'string' || !uuidPattern.test(value.file.id) ||
        typeof value.file.original_file_name !== 'string' || typeof value.file.mime_type !== 'string' ||
        !['pending', 'valid', 'invalid'].includes(String(value.file.validation_status))) return null
    file = value.file as PhotoConfiguration['file']
  }
  return {
    submission_id: value.submission_id, service_code: 'photo_print',
    selected_option_code: value.selected_option_code as string | null,
    selected_material: value.selected_material as PhotoMaterial | null,
    quantity: Number(value.quantity), selected_add_ons: value.selected_add_ons as PhotoAddOnCode[],
    name_to_display: value.name_to_display as string | null,
    options: options as PhotoOption[], file,
    ...(value.photo_preferences_version === 1 ? { photo_preferences_version: 1 as const, preferences_revision: value.preferences_revision as string } : {}),
  }
}

export function parsePhotoCostPreview(value: unknown): PhotoCostPreview | null {
  if (!isRecord(value) || typeof value.submission_id !== 'string' || !uuidPattern.test(value.submission_id) ||
      (value.status !== 'draft' && value.status !== 'payment_pending') || typeof value.is_locked !== 'boolean' ||
      !isRecord(value.branch) || typeof value.branch.id !== 'string' || typeof value.branch.name !== 'string' || typeof value.branch.address !== 'string' ||
      !isRecord(value.service) || value.service.code !== 'photo_print' || typeof value.service.display_name !== 'string' ||
      !isRecord(value.photo_configuration) || !isMode(value.photo_configuration.mode) ||
      typeof value.photo_configuration.option_code !== 'string' || typeof value.photo_configuration.option_name !== 'string' ||
      typeof value.photo_configuration.dimensions !== 'string' || !Number.isSafeInteger(value.photo_configuration.sets_or_pieces) ||
      (value.photo_configuration.quantity_label !== 'Sets' && value.photo_configuration.quantity_label !== 'Pieces') ||
      (value.photo_configuration.included_quantity_per_set !== null && (!Number.isSafeInteger(value.photo_configuration.included_quantity_per_set) || Number(value.photo_configuration.included_quantity_per_set) <= 0)) ||
      !Number.isSafeInteger(value.photo_configuration.total_physical_pieces) || !isMaterial(value.photo_configuration.material) ||
      typeof value.photo_configuration.material_display_name !== 'string' || typeof value.photo_configuration.white_background_required !== 'boolean' ||
      !isValidPhotoAddOnSelection(value.photo_configuration.selected_add_ons) ||
      (value.photo_configuration.name_to_display !== null && typeof value.photo_configuration.name_to_display !== 'string') ||
      money(value.photo_configuration.base_unit_amount) === null || !Number.isSafeInteger(value.photo_configuration.etc_seconds) ||
      !Array.isArray(value.photo_configuration.components) || !Array.isArray(value.files) || !Array.isArray(value.cost_items) ||
      money(value.subtotal_amount) === null || money(value.addon_amount) === null || money(value.total_amount) === null ||
      typeof value.uses_provisional_configuration !== 'boolean') return null

  const components: PhotoCostPreview['photo_configuration']['components'] = []
  for (const component of value.photo_configuration.components) {
    if (!isRecord(component) || typeof component.size_code !== 'string' || typeof component.display_name !== 'string' ||
        !Number.isSafeInteger(component.quantity) || Number(component.quantity) < 1 ||
        !Number.isSafeInteger(component.total_quantity) || Number(component.total_quantity) < 1) return null
    components.push({
      size_code: component.size_code,
      display_name: component.display_name,
      quantity: Number(component.quantity),
      total_quantity: Number(component.total_quantity),
    })
  }
  const files: PhotoCostPreview['files'] = []
  for (const file of value.files) {
    if (!isRecord(file) || typeof file.id !== 'string' || !uuidPattern.test(file.id) ||
        !Number.isSafeInteger(file.file_sequence) || Number(file.file_sequence) < 1 ||
        typeof file.original_file_name !== 'string' ||
        (file.mime_type !== 'image/jpeg' && file.mime_type !== 'image/png')) return null
    files.push({ id: file.id, file_sequence: Number(file.file_sequence), original_file_name: file.original_file_name, mime_type: file.mime_type })
  }
  const costItems: PhotoCostPreview['cost_items'] = []
  for (const item of value.cost_items) {
    if (!isRecord(item) || typeof item.id !== 'number' || typeof item.description !== 'string' || money(item.quantity) === null || money(item.unit_amount) === null || money(item.line_amount) === null) return null
    costItems.push({ id: item.id, description: item.description, quantity: Number(item.quantity), unit_amount: Number(item.unit_amount), line_amount: Number(item.line_amount) })
  }
  return {
    submission_id: value.submission_id,
    status: value.status,
    is_locked: value.is_locked,
    branch: { id: value.branch.id, name: value.branch.name, address: value.branch.address },
    service: { code: 'photo_print', display_name: value.service.display_name },
    photo_configuration: {
      mode: value.photo_configuration.mode,
      option_code: value.photo_configuration.option_code,
      option_name: value.photo_configuration.option_name,
      dimensions: value.photo_configuration.dimensions,
      sets_or_pieces: Number(value.photo_configuration.sets_or_pieces),
      quantity_label: value.photo_configuration.quantity_label,
      included_quantity_per_set: value.photo_configuration.included_quantity_per_set === null ? null : Number(value.photo_configuration.included_quantity_per_set),
      components,
      total_physical_pieces: Number(value.photo_configuration.total_physical_pieces),
      material: value.photo_configuration.material,
      material_display_name: value.photo_configuration.material_display_name,
      white_background_required: value.photo_configuration.white_background_required,
      selected_add_ons: value.photo_configuration.selected_add_ons as PhotoAddOnCode[],
      name_to_display: value.photo_configuration.name_to_display as string | null,
      base_unit_amount: Number(value.photo_configuration.base_unit_amount),
      etc_seconds: Number(value.photo_configuration.etc_seconds),
    },
    files,
    cost_items: costItems,
    subtotal_amount: Number(value.subtotal_amount),
    addon_amount: Number(value.addon_amount),
    total_amount: Number(value.total_amount),
    uses_provisional_configuration: value.uses_provisional_configuration,
  }
}

export function photoAddOnLabel(code: PhotoAddOnCode) {
  return code === 'with_name' ? 'With Name' : code === 'formal_attire' ? 'Formal Attire' : 'Toga'
}
