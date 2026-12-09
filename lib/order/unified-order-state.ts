import type { PhotoConfiguration, PhotoCostPreview, PhotoMode, PhotoMaterial, PhotoAddOnCode } from './registered-customer-photo-print'
import type { TarpaulinCatalog, TarpaulinCost, TarpaulinSelection } from './registered-customer-tarpaulin'

/** Only the three document services require AFA in unified customer ordering. */
export function isUnifiedDocumentService(service: string): boolean {
  return service === 'bw_print' || service === 'colored_print' || service === 'book_binding'
}

/** A protected configuration RPC can legitimately see a newly admitted file. */
export function isUnifiedAnalysisIncomplete(error: { code?: string; message?: string } | null | undefined): boolean {
  return error?.code === '55000' && ['SwiftPress B&W analysis is incomplete', 'SwiftPress Colored analysis is incomplete', 'SwiftPress Book Binding analysis is incomplete', 'Validated document files are required'].includes(error.message ?? '')
}

/** Frontend identities only. Never persist credentials, files or quotations. */
export function unifiedFileSetKey(files: ReadonlyArray<{ id: string }>): string {
  return JSON.stringify(files.map(file => file.id).sort())
}

export function unifiedAnalysisAttemptKey(role: 'registered' | 'guest', draft: string, service: string, fileSet: string, principal = ''): string {
  // The verified account is presentation identity only; server ownership remains authoritative.
  return `swiftpress:unified-analysis:${role}:${principal ? `${principal}:` : ''}${draft}:${service}:${fileSet}`
}

/** Deduplicate automatic admission only; protected recovery determines saved state. */
export function claimUnifiedAnalysis(storage: Pick<Storage, 'getItem' | 'setItem'>, key: string): boolean {
  if (storage.getItem(key)) return false
  storage.setItem(key, 'pending')
  return true
}

export type UnifiedPreferences = {
  finishingCode?: 'none' | 'staple' | 'folder' | import('./finishing-semantics').PhysicalFinishingCode
  finishingQuantity?: string
  paperSize?: 'short' | 'a4' | 'long' | 'a5'
  copies?: string
  titleLines?: string
  names?: string
  paperStock?: 'c2s_glossy_120' | 'c2s_glossy_150' | 'c2s_matte_150' | null
}

const record = (value: unknown): value is Record<string, unknown> => !!value && typeof value === 'object' && !Array.isArray(value)
const sorted = (value: unknown) => Array.isArray(value) ? JSON.stringify([...value].sort()) : null

/** Compare protected projections; never derive a payable price from configuration. */
export function unifiedQuoteMatchesConfiguration(configuration: unknown, quote: unknown): boolean {
  if (!record(configuration) || !record(quote) || configuration.submission_id !== quote.submission_id) return false
  if (record(quote.photo_configuration)) {
    const photo = quote.photo_configuration
    return configuration.selected_option_code === photo.option_code && configuration.quantity === photo.sets_or_pieces &&
      (configuration.selected_material === null || configuration.selected_material === photo.material) &&
      sorted(configuration.selected_add_ons) === sorted(photo.selected_add_ons) && configuration.name_to_display === photo.name_to_display
  }
  if (record(quote.configuration)) {
    const draft = configuration.draft, production = quote.configuration
    if (!record(draft) || !Array.isArray(configuration.sizes) || !Array.isArray(configuration.materials)) return false
    const size = configuration.sizes.find(value => record(value) && value.id === draft.size_id)
    const material = configuration.materials.find(value => record(value) && value.id === draft.material_id)
    return record(size) && record(material) && draft.quantity === production.quantity &&
      production.requested_width_ft === (draft.landscape ? size.long_side_ft : size.short_side_ft) &&
      production.requested_height_ft === (draft.landscape ? size.short_side_ft : size.long_side_ft) &&
      material.display_name === production.material_name_snapshot && draft.eyelets === production.eyelets &&
      draft.layout_design === production.layout_design &&
      (draft.layout_design_instructions ?? null) === (production.layout_design_instructions ?? null) &&
      (draft.hemming ? Number(production.hemming_units) > 0 : production.hemming_units === 0)
  }
  if (configuration.paper_size !== quote.paper_size || configuration.quantity !== quote.quantity) return false
  if (configuration.service_code === 'colored_print' && configuration.paper_stock !== quote.paper_stock) return false
  if (configuration.service_code === 'book_binding') return configuration.book_title_line_count === quote.book_title_line_count && configuration.book_name_count === quote.book_name_count
  const finishing = (value: unknown) => Array.isArray(value) ? value.map(item => record(item) ? JSON.stringify([item.finishing_code, item.quantity, item.target_file_id, item.target_page_number]) : '').sort() : null
  return JSON.stringify(finishing(configuration.finishing_items)) === JSON.stringify(finishing(quote.finishing_items))
}

/** Preference/file identity only: no browser pricing or payment authority. */
export type UnifiedPhotoSelection = {
  submissionId: string; fileId: string | null; mode: PhotoMode; optionCode: string
  material: PhotoMaterial | null; quantity: number; addOns: PhotoAddOnCode[]; nameToDisplay: string | null
}
export function unifiedPhotoSelectionKey(selection: UnifiedPhotoSelection): string {
  return JSON.stringify([selection.submissionId, selection.fileId, selection.mode, selection.optionCode,
    selection.mode === 'package' ? null : selection.material, selection.quantity,
    [...selection.addOns].sort(), selection.addOns.includes('with_name') ? selection.nameToDisplay : null])
}
export type UnifiedPhotoAuthority = { scope: string; configuration: string | null; quotation: string | null }

/** Called only with the protected projections already checked by the server page. */
export function unifiedPhotoAuthority(branchId: string, configuration: PhotoConfiguration, quote: PhotoCostPreview | null): UnifiedPhotoAuthority {
  const fileId = configuration.file?.id ?? null
  const option = configuration.options.find(option => option.code === configuration.selected_option_code)
  const key = option && configuration.file?.validation_status === 'valid' ? unifiedPhotoSelectionKey({
    submissionId: configuration.submission_id, fileId, mode: option.category, optionCode: option.code,
    material: configuration.selected_material, quantity: configuration.quantity,
    addOns: configuration.selected_add_ons, nameToDisplay: configuration.name_to_display,
  }) : null
  const photo = quote?.photo_configuration
  const quotation = key && quote && photo && !quote.is_locked && quote.status === 'draft' &&
    quote.branch.id === branchId && quote.submission_id === configuration.submission_id &&
    quote.files.length === 1 && quote.files[0].id === fileId && unifiedQuoteMatchesConfiguration(configuration, quote)
    ? unifiedPhotoSelectionKey({ submissionId: quote.submission_id, fileId, mode: photo.mode,
      optionCode: photo.option_code, material: photo.material, quantity: photo.sets_or_pieces,
      addOns: photo.selected_add_ons, nameToDisplay: photo.name_to_display }) : null
  return { scope: JSON.stringify([configuration.submission_id, branchId, fileId]), configuration: key, quotation }
}

export function unifiedTarpaulinSelectionKey(submissionId: string, fileId: string | null, selection: TarpaulinSelection): string {
  return JSON.stringify([submissionId, fileId, selection.size_id, selection.material_id, selection.landscape,
    selection.quantity, selection.eyelets, selection.hemming, selection.layout_design,
    selection.layout_design ? selection.layout_design_instructions ?? null : null])
}

/** Identity from existing validated server projections; no rates or browser price calculation. */
export function unifiedTarpaulinAuthority(branchId: string, catalog: TarpaulinCatalog, quote: TarpaulinCost | null,
  files: ReadonlyArray<{ id: string; validation_status: string }>): UnifiedPhotoAuthority {
  const fileId = files.length === 1 && files[0].validation_status === 'valid' ? files[0].id : null
  const draft = catalog.draft
  const key = fileId && draft ? unifiedTarpaulinSelectionKey(catalog.submission_id, fileId, draft) : null
  const production = quote?.configuration
  const productionIds = production as unknown as Record<string, unknown> | undefined
  const quotation = key && draft && production && quote && !quote.is_locked && quote.status === 'draft' &&
    productionIds?.tarpaulin_size_id === draft.size_id && productionIds?.tarpaulin_material_id === draft.material_id &&
    quote.service.code === 'tarpaulin_printing' && quote.branch.id === branchId && quote.submission_id === catalog.submission_id &&
    quote.files.length === 1 && quote.files[0].file_id === fileId && unifiedQuoteMatchesConfiguration(catalog, quote)
    ? unifiedTarpaulinSelectionKey(quote.submission_id, fileId, { size_id: draft.size_id, material_id: draft.material_id,
      landscape: production.orientation === 'landscape', quantity: production.quantity,
      eyelets: production.eyelets as TarpaulinSelection['eyelets'], hemming: production.hemming_units > 0,
      layout_design: production.layout_design, layout_design_instructions: production.layout_design_instructions }) : null
  return { scope: JSON.stringify([catalog.submission_id, branchId, fileId]), configuration: key, quotation }
}
