// Local-only fixtures. No credentials, environment reads, network, or database client.
import { readFileSync, existsSync } from 'node:fs'
import { resolve, dirname, extname } from 'node:path'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'

const requirePackage = createRequire(import.meta.url)
export const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..')
export const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
export const labels = { bw_print: 'B&W Print', colored_print: 'Colored Print', book_binding: 'Book Binding', photo_print: 'Photo Print', tarpaulin_printing: 'Tarpaulin Print' }

export function fixture(service = 'bw_print', state = 'completed') {
  const file = { id: id(2), file_sequence: 1, original_file_name: service === 'photo_print' ? 'Customer_Photo.png' : 'Lecture_Notes.pdf', mime_type: service === 'photo_print' ? 'image/png' : 'application/pdf', extension: service === 'photo_print' ? 'png' : 'pdf', size_bytes: 2400000, validation_status: 'valid', validation_message: null, page_count: 1, has_preview: true }
  const context = { submission_id: id(1), branch_id: id(3), service_code: service, branch_locked: true, maximum_files: service === 'photo_print' || service === 'tarpaulin_printing' ? 1 : 10, maximum_file_size_bytes: 52428800, allowed_extensions: service === 'photo_print' ? ['png', 'jpg'] : ['pdf', 'docx'], allowed_mime_types: service === 'photo_print' ? ['image/png', 'image/jpeg'] : ['application/pdf', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'], file_count: 1, can_upload_more: service !== 'photo_print' && service !== 'tarpaulin_printing', next_file_sequence: service === 'photo_print' || service === 'tarpaulin_printing' ? null : 2, next_storage_object_name: service === 'photo_print' || service === 'tarpaulin_printing' ? null : `registered/${id(4)}/${id(1)}/2`, files: [Object.fromEntries(Object.entries(file).filter(([key]) => !['page_count', 'has_preview'].includes(key)))], pending_removals: [] }
  const configuration = service === 'book_binding' ? { submission_id: id(1), service_code: service, paper_size: 'a4', quantity: 2, book_title_line_count: 1, book_name_count: 1 } : service === 'photo_print' ? {
    submission_id: id(1), service_code: service, selected_option_code: 'synthetic_photo', selected_material: 'matte', quantity: 2, selected_add_ons: [], name_to_display: null, file,
    options: [{ code: 'synthetic_photo', category: 'loose_print', display_name: 'Synthetic photo size', description: 'Isolated fixture option', included_quantity: null, default_material: 'matte', configuration: { dimensions: 'Fixture dimensions', components: [], add_ons: {} }, rates: [{ material: 'matte', amount: 12 }] }],
  } : service === 'tarpaulin_printing' ? {
    submission_id: id(1), quantity: 2, draft: { size_id: id(8), material_id: id(9), landscape: false, quantity: 2, eyelets: 'four_corner_eyelets', hemming: false, layout_design: false }, settings: { maximum_quantity: 100, recommended_resolution_dpi: 150, is_provisional: true }, sizes: [{ id: id(8), display_label: 'Synthetic fixed size', short_side_ft: 2, long_side_ft: 3 }], materials: [{ id: id(9), display_name: 'Synthetic material', is_default: true, is_provisional: true }], rates: [{ size_id: id(8), material_id: id(9), amount: 24 }], addons: [{ code: 'four_corner_eyelets', display_name: 'Four corner eyelets', is_default: true, amount: 0 }],
  } : { submission_id: id(1), service_code: service, paper_size: 'a4', ...(service === 'colored_print' ? { paper_stock: null } : {}), quantity: 2, finishing_items: [], files: [file] }
  const analysis = { submission_id: id(1), service_code: service, files: [{ file_id: file.id, file_sequence: 1, original_file_name: file.original_file_name, validation_status: 'valid', analysis: { status: state, total_pages: state === 'completed' ? 1 : null, pages: state === 'completed' ? [{ page_number: 1, tier_code_snapshot: service === 'colored_print' ? 'colored_minimum' : 'bw_minimum', tier_name_snapshot: 'Minimum', has_graphic: false, black_coverage_pct: 1, is_blank: false, commercial_coverage_pct: 20, visual_content_union_pct: 0, visual_only: false, visual_content_state: 'NOT_DETECTED', logo_state: 'NOT_DETECTED', colored_pricing_coverage_pct: 8, page_classification: 'ACTUAL_COLOR', pricing_family: 'colored' }] : [] } }] }
  const quote = { submission_id: id(1), status: 'draft', is_locked: false, branch: { id: id(3), name: 'Synthetic Branch', address: 'Local QA only' }, service: { code: service, display_name: labels[service] }, paper_size: 'a4', quantity: 2, book_title_line_count: 1, book_name_count: 1, total_pages: 1, printable_pages: 1, blank_pages: 0, paper_stock: null, paper_stock_display_name: 'Standard Bond', uses_provisional_configuration: false, files: [file], finishing_items: [], cost_items: [{ id: 1, item_type: 'document_page', description: 'Synthetic authoritative line', quantity: 2, unit_amount: 12, line_amount: 24, is_provisional_snapshot: false, metadata: {} }], subtotal_amount: 24, finishing_amount: 0, total_amount: 24, calculation_snapshot: {} }
  if (service === 'photo_print') Object.assign(quote, { addon_amount: 0, photo_configuration: { mode: 'loose_print', option_code: 'synthetic_photo', option_name: 'Synthetic photo size', dimensions: 'Fixture dimensions', sets_or_pieces: 2, quantity_label: 'Pieces', included_quantity_per_set: null, components: [], total_physical_pieces: 2, material: 'matte', material_display_name: 'Matte Photo Paper', white_background_required: false, selected_add_ons: [], name_to_display: null, base_unit_amount: 12, etc_seconds: 30 } })
  if (service === 'tarpaulin_printing') Object.assign(quote, { addon_amount: 0, files: [{ file_id: file.id, original_file_name: file.original_file_name, extension: 'pdf', canonical_mime_type: 'application/pdf', canonical_sha256_hex: 'a'.repeat(64) }], configuration: { tarpaulin_size_id: id(8), tarpaulin_material_id: id(9), requested_width_ft: 2, requested_height_ft: 3, area_sq_ft: 6, perimeter_ft: 10, material_name_snapshot: 'Synthetic material', quantity: 2, orientation: 'portrait', eyelets: 'four_corner_eyelets', eyelet_installed_units: 4, eyelet_chargeable_units: 0, hemming_units: 0, layout_design: false, recommended_resolution_dpi: 150, selected_add_ons: [] }, production_window: { minimum_seconds: 86400, maximum_seconds: 86400, status: 'available', unavailable_reason: null } })
  return { service, state, file, context, configuration, analysis, quote }
}

export function fixtureLoader(data, overrides = {}) {
  const cache = new Map()
  const calls = []
  const rpc = async name => {
    calls.push(name)
    if (['registered_document_preferences','guest_document_preferences','manual_document_preferences'].includes(name)) return overrides.pendingPreferences ?? { data: null, error: { code: 'PGRST202' } }
    if (overrides.rpc) { const result = overrides.rpc(name); if (result !== undefined) return result }
    if (['registered_photo_preferences','guest_photo_preferences','manual_photo_preferences'].includes(name)) return {data:null,error:{code:'PGRST202'}}
    if (name.includes('upload_context')) return { data: data.context, error: null }
    if (name.includes('canonical_preview_artifact')) return { data: { ready: true }, error: null }
    if (name === 'get_registered_customer_file_analysis_status') return { data: { submission_id: id(1), files: data.analysis.files.map(file => ({ file_id: file.file_id, analysis: file.analysis && { status: file.analysis.status } })) }, error: null }
    if (name.includes('analysis_results')) return { data: data.analysis, error: null }
    if (name === 'customer_finishing_prices') return { data: { staple: 0, folder_short: 6, folder_long: 7 }, error: null }
    if (name.endsWith('_document_finishing_options')) return { data: { submission_id: id(1), branch_id: id(3), service_code: data.service, finishing_availability: ['folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'].map(code => ({ code, is_active: true, quantity_available: 10, status: 'available' })) }, error: null }
    if (name.endsWith('_configuration') || name.endsWith('_preferences')) return { data: data.configuration, error: null }
    if (name.endsWith('_cost_preview')) return { data: data.quote, error: null }
    throw new Error(`Fixture disallows RPC: ${name}`)
  }
  const supabase = { rpc: (...args) => { const request = Promise.resolve(rpc(...args)); request.abortSignal = () => request; return request }, from: () => { const builder = { select: () => builder, eq: () => builder, maybeSingle: async () => ({ data: { id: id(3), name: 'Synthetic Branch', address: 'Local QA only', code: data.service, display_name: labels[data.service], allows_registered_orders: true }, error: null }) }; return builder } }
  function load(relative) {
    let file = resolve(root, relative)
    if (!extname(file)) file = ['.ts', '.tsx', '.mjs'].map(extension => file + extension).find(existsSync) ?? file
    if (cache.has(file)) return cache.get(file).exports
    if (overrides.modules?.[file]) return overrides.modules[file]
    const loaded = { exports: {} }; cache.set(file, loaded)
    const source = readFileSync(file, 'utf8')
    const requireModule = specifier => {
      if (specifier === 'react' && overrides.react && file.endsWith('photo-preferences-form.tsx')) return {...overrides.react,useLayoutEffect:overrides.react.useLayoutEffect===React.useLayoutEffect?()=>{}:overrides.react.useLayoutEffect}
      if (specifier === 'react' && overrides.react && file.endsWith('configuration-save-state.tsx')) return { ...overrides.react, useContext: () => ({ saved: false, revision: '' }), useRef: overrides.react.useRef !== React.useRef ? overrides.react.useRef : initial => ({ current: initial }), useEffect() {}, useLayoutEffect() {} }
      if (specifier === 'react' && overrides.react && (file.endsWith(overrides.reactFile ?? 'unified-order-workflow.tsx') || (['photo-print-setup.tsx','photo-print-form.tsx'].includes(overrides.reactFile) && file.endsWith('photo-preferences-form.tsx')))) return overrides.react
      if (specifier === '@/web/nav') return { useRouter: () => overrides.router ?? { refresh() {}, replace() {}, push() {} }, usePathname: () => overrides.pathname ?? '/order/draft/fixture', notFound: () => { throw new Error('NOT_FOUND') }, redirect: path => { throw new Error('REDIRECT:' + path) } }
      if (specifier === '@/web/link') return { __esModule: true, default: ({ children, ...props }) => { const safe = { ...props }; delete safe.prefetch; return React.createElement('a', safe, children) } }
      if (specifier === '@/web/image') return { __esModule: true, default: props => { const safe = { ...props }; delete safe.priority; delete safe.unoptimized; return React.createElement('img', safe) } }
      if (specifier === 'server-only') return {}
      if (!specifier.startsWith('.') && !specifier.startsWith('@/')) return requirePackage(specifier)
      const target = specifier.startsWith('@/') ? resolve(root, specifier.slice(2)) : resolve(dirname(file), specifier)
      const injected = ['.ts', '.tsx', ''].map(extension => overrides.modules?.[target + extension]).find(Boolean)
      if (injected) return injected
      if (target.includes('/lib/auth/') || target.includes('\\lib\\auth\\')) return { requireBranchAdmin: async () => ({ supabase, branchId: id(3) }), getGuestSession: async () => ({ status: 'open' }), requireRegisteredCustomer: async () => ({ supabase, customerId: id(101) }), readGuestCredentials: async () => ({ sessionId: id(4), token: 'synthetic-not-a-credential' }) }
      if (/lib[/\\]supabase[/\\]/.test(target)) return { createClient: () => supabase, createAdminClient: () => supabase }
      if (target.endsWith('shop-branding')) return { getPublicShopBranding: async () => ({ shop_name: 'SwiftPress', show_pricing: true }) }
      if (target.endsWith('guest-analysis-overview')) return { readGuestAnalysisOverview: async () => ({ errorCode: null, results: { ...data.analysis, state: data.state } }) }
      if (target.endsWith('canonical-pdf-preview')) return { CanonicalPdfPreview: () => React.createElement('p', null, 'Protected preview fixture') }
      if (target.endsWith('canonical-preview')) return { GuestCanonicalPreview: () => React.createElement('p', null, 'Protected Guest preview fixture') }
      if (target.endsWith('active-order-exit')) return { ActiveOrderExit: props => React.createElement('button', { type: 'button', className: props.className }, props.label ?? 'Choose Service') }
      if (/actions$/.test(target) || target.endsWith('customer-account-menu') || target.endsWith('notification-list')) return new Proxy({}, { get: (_, name) => name === '__esModule' ? true : () => null })
      return load(target)
    }
    new Function('exports', 'require', 'module', ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX, esModuleInterop: true } }).outputText)(loaded.exports, requireModule, loaded)
    if(overrides.react&&/photo-print-(setup|form)\.tsx$/.test(file))for(const key of Object.keys(loaded.exports)){
      const component=loaded.exports[key];loaded.exports[key]=props=>{const element=component(props);return typeof element?.type==='function'?element.type(element.props):element}
    }
    return loaded.exports
  }
  return { load, calls }
}

export async function resolveAsync(element) {
  if (Array.isArray(element)) return Promise.all(element.map(resolveAsync))
  if (!React.isValidElement(element)) return element
  if (element.type?.constructor?.name === 'AsyncFunction') return resolveAsync(await element.type(element.props))
  if (!element.props.children) return element
  const children = await resolveAsync(element.props.children)
  return Array.isArray(children) ? React.cloneElement(element, {}, ...children) : React.cloneElement(element, {}, children)
}
export async function renderDraft(role, data, overrides) {
  const harness = fixtureLoader(data, overrides)
  const path = role === 'registered' ? 'app/order/draft/[submissionId]/page.tsx' : 'app/guest/order/draft/[submissionId]/page.tsx'
  const tree = await harness.load(path).default({ params: Promise.resolve({ submissionId: id(1) }) })
  return { html: renderToStaticMarkup(await resolveAsync(tree)), calls: harness.calls }
}
