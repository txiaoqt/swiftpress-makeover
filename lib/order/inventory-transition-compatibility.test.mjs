import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'

function load(path, extra = '', resolve = () => ({})) {
  const source = readFileSync(path, 'utf8') + extra
  const code = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } }).outputText
  const cjsModule = { exports: {} }
  new Function('exports', 'module', 'require', code)(cjsModule.exports, cjsModule, resolve)
  return cjsModule.exports
}
const semantics = load('lib/order/finishing-semantics.ts')
const availability = semantics.physicalFinishingCodes.map(code => ({ code, is_active: true, quantity_available: 10, status: 'available' }))
const id = '00000000-0000-4000-8000-000000000001'
for (const [kind, parserName] of [['bw','parseBwPrintConfiguration'], ['colored','parseColoredPrintConfiguration']]) {
  const parser = load(`lib/order/registered-customer-${kind}-print.ts`, '', () => semantics)[parserName]
  const old = { submission_id: id, service_code: `${kind}_print`, paper_size: 'short', ...(kind === 'colored' ? { paper_stock: null } : {}), quantity: 1, files: [], finishing_items: [{ finishing_code: 'folder', quantity: 3, target_file_id: null, target_page_number: null }] }
  test(`${kind} old configuration preserves legacy Folder and absent capability`, () => {
    assert.equal(parser(old).finishing_availability, null)
    assert.equal(parser(old).finishing_items[0].quantity, 3)
  })
  test(`${kind} new availability parses; malformed present capability fails closed`, () => {
    assert.deepEqual(parser({ ...old, finishing_availability: availability }).finishing_availability, availability)
    for (const bad of [null, [], [{ code: 'folder' }]]) assert.equal(parser({ ...old, finishing_availability: bad }), null)
  })
}
const { createRequire } = await import('node:module')
const require = createRequire(import.meta.url)
const quantity = load('lib/order/positive-quantity.ts')
const quantityInput = load('components/order/positive-quantity-input.tsx', '', name => {
  if (name === 'react' || name === 'react/jsx-runtime') return require(name)
  assert.equal(name, '@/lib/order/positive-quantity')
  return quantity
})
function selectorImports(name) {
  if (name === 'react' || name === 'react/jsx-runtime') return require(name)
  if (name === '@/components/order/positive-quantity-input') return quantityInput
  assert.equal(name, '../../lib/order/finishing-semantics')
  return semantics
}
const selector = load('components/order/finishing-selection.tsx', '', selectorImports).FinishingSelection
function render(capability, value) { return renderToStaticMarkup(React.createElement(selector, { value, availability: capability, quantity: '3', onChange() {}, onQuantityChange() {} })) }
test('old selector exposes only legacy families and Folder quantity', () => {
  const html = render(null, 'folder')
  assert.match(html, /Folder quantity/)
  assert.match(html, /name="folder_quantity"/)
  assert.match(html, /name="finishing_code" value="folder"/)
  assert.match(html, /name="finishing_capability" value="legacy"/)
  assert.doesNotMatch(html, /Expanding Envelope|Brown Envelope|folder_short|folder_long/)
  assert.doesNotMatch(html, /Choose Short or Long/)
})
test('migrated generic Folder keeps its quantity and requires an explicit size', () => {
  const html = render(availability, 'folder')
  assert.match(html, /<option[^>]*value="folder"[^>]*selected=""[^>]*>Folder<\/option>/)
  assert.match(html, /name="finishing_code" value="folder"/)
  assert.match(html, /name="finishing_capability" value="physical"/)
  assert.match(html, /Choose Short or Long to continue/)
  assert.match(html, />Short<\/button>/)
  assert.match(html, />Long<\/button>/)
  assert.match(html, /name="folder_quantity"[^>]*value="3"/)
  assert.doesNotMatch(html, /aria-pressed="true"/)
  assert.doesNotMatch(html, /value="folder_(short|long)"/)
  assert.match(render(availability.map(row => ({ ...row, status: 'not_available' })), 'folder'), /NOT AVAILABLE/)
  assert.match(render(availability.map(row => ({ ...row, quantity_available: 0 })), 'folder'), /OUT OF STOCK/)
})
test('new selector renders physical sizes, quantity and stock status', () => {
  const html = render(availability, 'folder_short')
  assert.match(html, /Expanding Envelope/)
  assert.match(html, /Brown Envelope/)
  assert.match(html, /Short/)
  assert.match(html, /Long/)
  assert.match(html, /value="folder_short"/)
  assert.match(render(availability.map(row => ({ ...row, is_active: false, status: 'not_available' })), 'folder_short'), /NOT AVAILABLE/)
})
const movement = { item_code: 'lamination_unit', item_display_name: 'Lamination', category: 'finishing', base_unit: 'piece', reporting_unit: null, units_per_reporting_unit: 1, manual_restock: 10, manual_adjustment: -1, automatic_consumption: 2, consumption_in_reporting_unit: null, net_movement: 7, transaction_count: 3 }
const classification = load('lib/payments/reporting-classification.ts')
const branch = load('lib/staff/branch-admin-reports.ts', '\nexports.testMovement = parseMovement;', name => name === '../payments/reporting-classification' ? classification : {})
test('Branch report movement accepts exact old/new shapes and signed System value', () => {
  assert.equal(branch.testMovement(movement).systemAdjustment, 0)
  assert.equal(branch.testMovement({ ...movement, system_adjustment: -0.5 }).systemAdjustment, -0.5)
  assert.deepEqual([branch.testMovement(movement).transferDispatch, branch.testMovement(movement).transferReceipt, branch.testMovement(movement).transferReturn], [0, 0, 0])
  const transferred = branch.testMovement({ ...movement, system_adjustment: 0, transfer_dispatch: 5, transfer_receipt: 3, transfer_return: 2 })
  assert.deepEqual([transferred.transferDispatch, transferred.transferReceipt, transferred.transferReturn, transferred.netMovement], [5, 3, 2, 7])
})
test('Branch report movement rejects unknown keys and missing unrelated keys', () => {
  assert.equal(branch.testMovement({ ...movement, unexpected: 0 }), null)
  const missing = { ...movement }; delete missing.manual_adjustment
  assert.equal(branch.testMovement(missing), null)
  assert.equal(branch.testMovement({ ...movement, system_adjustment: null }), null)
})
const superAdmin = load('lib/super-admin/reporting-and-export.ts', '\nexports.testMovement = value => parse(reportSpec.resource_utilization, normalizeLegacyReport({resource_utilization: [value]}).resource_utilization)[0];')
const globalMovement = { branch_id: id, branch_name: 'Branch', ...movement }
test('Super Admin exact old rows normalize before strict new schema; signed new rows parse', () => {
  assert.equal(superAdmin.testMovement(globalMovement).system_adjustment, 0)
  assert.equal(superAdmin.testMovement({ ...globalMovement, system_adjustment: -0.5 }).system_adjustment, -0.5)
  const transferred = superAdmin.testMovement({ ...globalMovement, system_adjustment: 0, transfer_dispatch: 5, transfer_receipt: 3, transfer_return: 2 })
  assert.deepEqual([transferred.transfer_dispatch, transferred.transfer_receipt, transferred.transfer_return, transferred.net_movement], [5, 3, 2, 7])
  assert.deepEqual([superAdmin.testMovement(globalMovement).transfer_dispatch, superAdmin.testMovement(globalMovement).transfer_receipt, superAdmin.testMovement(globalMovement).transfer_return], [0, 0, 0])
})
test('Super Admin normalization preserves strict unknown/missing-key rejection', () => {
  assert.throws(() => superAdmin.testMovement({ ...globalMovement, unexpected: 0 }))
  const missing = { ...globalMovement }; delete missing.manual_adjustment
  assert.throws(() => superAdmin.testMovement(missing))
  assert.throws(() => superAdmin.testMovement({ ...globalMovement, system_adjustment: null }))
})
const page = load('app/super-admin/inventory/page.tsx', '', name => {
  if (name === 'react/jsx-runtime') return require(name)
  if (name === 'node:crypto') return { randomUUID: () => id }
  if (name.endsWith('auth/super-admin')) return { requireSuperAdmin: async () => ({ supabase: { auth: { getClaims: async () => ({ data: { claims: { sub: id } }, error: null }) } } }) }
  if (name.endsWith('inventory-administration') && name.includes('lib/')) return { getInventoryAdministration: async () => workspace }
  return { InventoryAdministrationLive: () => null }
})
let workspace
for (const codes of [[], ['black_ink'], ['black_ink','cyan_ink','magenta_ink'], ['black_ink','cyan_ink','magenta_ink','yellow_ink']]) {
  test(`Inventory Administration stays focused on stock with ${codes.length} physical definitions`, async () => {
    workspace = { inventory: { summary: { branch_count: 0, low_stock_count: 0, out_of_stock_count: 0 }, items: codes.map(code => ({ code, inventory_item_id: code, item_is_active: false })), branches: [] } }
    const screen = page.default({ searchParams: Promise.resolve({}) })
    assert.equal(screen.props.role, 'super_admin')
    const content = screen.props.children
    const element = await content.type(content.props)
    const inventory = element.props.workspace ? element : element.props.children.find(child => child?.props?.workspace)
    assert.ok(inventory?.props.workspace)
    assert.equal(inventory.props.workspace, workspace)
  })
}
test('Registered and Guest actions retain legacy Folder forwarding', () => {
  for (const path of ['app/order/draft/[submissionId]/configuration/actions.ts','app/guest/order/draft/[submissionId]/configuration/actions.ts']) {
    const source = readFileSync(path, 'utf8')
    assert.match(source, /'none',\s*'staple',\s*'folder'/)
    assert.match(source, /finishing === 'folder' \|\| isPhysicalFinishing\(finishing\)/)
    assert.match(source, /p_folder_quantity:/)
  }
})

function zero(keys) { return Object.fromEntries(keys.split(' ').map(key => [key, 0])) }
const serviceCodes = ['bw_print','colored_print','book_binding','photo_print','tarpaulin_printing']
const fullBranch = {
  report: { branch_name: 'Branch', branch_address: 'Address', start_date: '2026-10-01', end_date: '2026-10-03', generated_at: '2026-10-03T00:00:00Z', currency: 'PHP' },
  kpis: zero('orders_received confirmed_orders completed_orders collected_revenue successful_payment_count average_order_value registered_orders walk_in_orders unique_registered_customers walk_in_customer_visits total_customers_served released_orders active_orders current_queue_count low_stock_items'),
  order_operations: { current_status_counts: zero('pending confirmed processing ready_for_claiming completed'), peak_ordering_hour: null },
  customer_activity: zero('unique_registered_customers walk_in_customer_visits total_customers_served'),
  revenue_payments: { ...zero('collected_revenue successful_payment_count average_order_value'), by_payment_method: zero('cash gcash_counter gcash_online'), by_order_type: zero('registered walk_in') },
  daily_sales: [], inventory_status: [], resource_utilization: [movement],
  service_performance: serviceCodes.map(service_code => ({ service_code, service_display_name: service_code, ...zero('orders_received percentage_of_orders completed_orders successful_payments collected_revenue average_order_value'), output_quantity: null, output_unit: 'piece' })),
  queue_performance: { ...zero('queue_entries current_queue_count'), average_queue_wait_seconds: null, longest_queue_wait_seconds: null, average_job_duration_seconds: null, average_confirmation_to_ready_seconds: null },
  tarpaulin_production: zero('orders_received completed_orders pieces_received square_feet_received'),
}
test('complete Branch report payloads parse for both database contracts', () => {
  assert.equal(branch.parseBranchAdminReport(fullBranch).resourceUtilization[0].systemAdjustment, 0)
  assert.equal(branch.parseBranchAdminReport(fullBranch).financialReconciliation, null)
  assert.equal(branch.parseBranchAdminReport({ ...fullBranch, resource_utilization: [{ ...movement, system_adjustment: -0.5 }] }).resourceUtilization[0].systemAdjustment, -0.5)
  assert.equal(branch.parseBranchAdminReport({ ...fullBranch, resource_utilization: [{ ...movement, unknown: 1 }] }), null)
  const missing = { ...fullBranch }; delete missing.queue_performance
  assert.equal(branch.parseBranchAdminReport(missing), null)
})
test('public Branch parser preserves the current receipt contract and fails closed on invalid versions', () => {
  const current = JSON.parse(readFileSync('tests/order/fixtures/mr08-report-v2.json', 'utf8')).day14
  const parsed = branch.parseBranchAdminReport(current)
  assert.equal(parsed.kpis.collectedRevenue, 10)
  assert.equal(parsed.financialReconciliation.totals.operating_collections, 10)
  assert.equal(parsed.financialReconciliation.totals.cancelled_order_receipts, 8)
  assert.equal(parsed.financialReconciliation.totals.gross_verified_receipts, 32)
  assert.equal(branch.parseBranchAdminReport({ ...current, reporting_contract_version: 3 }), null)
  const missing = { ...current }; delete missing.financial_reconciliation
  assert.equal(branch.parseBranchAdminReport(missing), null)
  const invalid = structuredClone(current)
  invalid.financial_reconciliation.totals.gross_verified_receipts += 0.01
  assert.equal(branch.parseBranchAdminReport(invalid), null)
})
const fullSuper = load('lib/super-admin/reporting-and-export.ts', '\nexports.spec = reportSpec; exports.testReport = value => parse(reportSpec, normalizeLegacyReport(value));')
function fixture(spec) {
  if (Array.isArray(spec)) return typeof spec[0] === 'string' ? spec[0] : []
  if (spec && typeof spec === 'object') return Object.fromEntries(Object.entries(spec).map(([key, value]) => [key, fixture(value)]))
  if (spec.startsWith('nullable')) return null
  if (spec === 'uuid') return id
  if (spec === 'date') return '2026-10-03'
  if (spec === 'timestamp') return '2026-10-03T00:00:00Z'
  if (spec === 'text') return 'Value'
  if (spec === 'boolean') return false
  return spec === 'positive' ? 1 : 0
}
test('complete Super Admin report schema accepts only supported old/new contracts', () => {
  const report = { ...fixture(fullSuper.spec), resource_utilization: [globalMovement] }
  assert.equal(fullSuper.testReport(report).resource_utilization[0].system_adjustment, 0)
  assert.equal(fullSuper.testReport({ ...report, resource_utilization: [{ ...globalMovement, system_adjustment: -0.5 }] }).resource_utilization[0].system_adjustment, -0.5)
  assert.throws(() => fullSuper.testReport({ ...report, unexpected: 1 }))
  const missing = { ...report }; delete missing.queue_performance
  assert.throws(() => fullSuper.testReport(missing))
})
test('selector family interaction chooses an available physical variant', () => {
  const interactive = load('components/order/finishing-selection.tsx', '', name => name === 'react' ? { useId: () => 'selector' } : selectorImports(name)).FinishingSelection
  let selected
  const element = interactive({ value: 'none', availability, quantity: '1', onChange: value => { selected = value }, onQuantityChange() {} })
  element.props.children[1].props.onChange({ target: { value: 'expanding_envelope' } })
  assert.equal(selected, 'expanding_envelope_short')
  const legacy = interactive({ value: 'none', availability: null, quantity: '1', onChange: value => { selected = value }, onQuantityChange() {} })
  legacy.props.children[1].props.onChange({ target: { value: 'folder' } })
  assert.equal(selected, 'folder')
})
test('historical Folder changes only after Short or Long is clicked', () => {
  const interactive = load('components/order/finishing-selection.tsx', '', name => name === 'react' ? { useId: () => 'selector' } : selectorImports(name)).FinishingSelection
  for (const [index, expected] of [[0, 'folder_short'], [1, 'folder_long']]) {
    let selected = null
    const element = interactive({ value: 'folder', availability, quantity: '3', onChange: value => { selected = value }, onQuantityChange() {} })
    assert.equal(selected, null)
    const physical = element.props.children[5]
    physical.props.children[1].props.children[1].props.children[index].props.onClick()
    assert.equal(selected, expected)
  }
})
test('Registered form blocks migrated generic Folder before either save action', async () => {
  let saves = 0
  const actions = { saveRegisteredCustomerBwPrintConfiguration: async () => { saves++ }, saveRegisteredCustomerColoredPrintConfiguration: async () => { saves++ } }
  const hooks = { useRef: () => ({ current: false }), useState: initial => [typeof initial === 'function' ? initial() : initial, () => {}] }
  const form = load('app/order/draft/[submissionId]/configuration/bw-print-configuration-form.tsx', '', name => {
    if (name === 'react') return hooks
    if (name === 'react/jsx-runtime') return require(name)
    if (name === '@/web/nav') return { useRouter: () => ({ push() {} }) }
    if (name === './actions') return actions
    if (name === '@/components/order/use-document-autosave') return { useDocumentAutosave: () => ({ form: null }) }
    if (name === '@/lib/order/configuration-save') return load('lib/order/configuration-save.ts')
    if (name === '@/components/order/configuration-save-state') return load('components/order/configuration-save-state.tsx', '', dependency => {
      if (dependency === 'react') return { ...React, ...hooks, useContext: () => ({ saved: false, revision: '' }), useRef: initial => ({ current: initial }), useEffect() {}, useLayoutEffect() {} }
      if (dependency === 'react/jsx-runtime') return require(dependency)
      return load('lib/order/configuration-save.ts')
    })
    if (name.includes('unified-order-workflow')) return { useUnifiedOrder: () => null }
    if (name === '@/lib/order/positive-quantity') return quantity
    if (name === '@/components/order/positive-quantity-input') return quantityInput
    if (name.includes('finishing-semantics')) return semantics
    if (name.includes('registered-customer-book-binding-configuration')) return { postgresIntegerMaximum: 2147483647 }
    if (name.includes('registered-customer-colored-print')) return { isValidColoredStockSize: () => true }
    return { FinishingSelection: () => null, StatusNotice: () => null }
  }).BwPrintConfigurationForm
  for (const service_code of ['bw_print', 'colored_print']) {
    const element = form({ initialConfiguration: { submission_id: id, service_code, paper_size: 'short', paper_stock: null, quantity: 1, files: [], finishing_items: [{ finishing_code: 'folder', quantity: 3 }], finishing_availability: availability }, blankPageKeys: [], printablePageKeys: [] })
    let prevented = false
    await element.props.onSubmit({ preventDefault() { prevented = true } })
    assert.equal(prevented, true)
    assert.equal(saves, 0)
  }
})
test('Guest physical capability rejects generic Folder; legacy capability forwards it', async () => {
  const calls = []
  const guest = load('app/guest/order/draft/[submissionId]/configuration/actions.ts', '', name => {
    if (name.includes('finishing-semantics')) return semantics
    if (name === '@/web/nav') return { redirect: () => { throw new Error('redirect') } }
    if (name.includes('guest-session')) return { readGuestCredentials: async () => ({ sessionId: id, token: 'test' }) }
    if (name.includes('book-binding-configuration')) return { postgresIntegerMaximum: 2147483647, postgresSmallintMaximum: 32767 }
    if (name.includes('registered-customer-bw-print')) return { isBwPaperSize: value => value === 'short', parseBwPrintConfiguration: () => ({}), parseBwCostPreview: () => ({}) }
    if (name.includes('registered-customer-colored-print')) return { isColoredPaperSize: value => value === 'short', isColoredPaperStock: () => false, isValidColoredStockSize: () => true, parseColoredPrintConfiguration: () => ({}), parseColoredCostPreview: () => ({}) }
    if (name.includes('registered-customer-photo-print')) return {}
    if (name.includes('supabase/admin')) return { createAdminClient: () => ({ rpc: async (rpc, args) => { calls.push({ rpc, args }); return { data: {}, error: null } } }) }
    return {}
  })
  for (const save of [guest.saveGuestBwPrintConfiguration, guest.saveGuestColoredPrintConfiguration]) {
    const data = new FormData()
    for (const [key, value] of Object.entries({ paper_size: 'short', paper_stock: '', quantity: '1', finishing_code: 'folder', folder_quantity: '3', finishing_capability: 'physical' })) data.set(key, value)
    assert.deepEqual(await save(id, { status: 'idle', message: '' }, data), { status: 'error', message: 'Choose Short or Long for Folder before continuing.' })
    assert.equal(calls.length, 0)
    data.set('finishing_capability', 'legacy')
    await assert.rejects(save(id, { status: 'idle', message: '' }, data), /redirect/)
    assert.equal(calls.at(-2).args.p_finishing_code, 'folder')
    assert.equal(calls.at(-2).args.p_folder_quantity, 3)
    calls.length = 0
  }
})

for (const family of ['folder', 'expanding_envelope', 'brown_envelope']) {
  test(`${family}: disable empty family, prefer stocked size, reject excess quantity`, () => {
    const Selector = load('components/order/finishing-selection.tsx', '', name =>
      name === 'react' ? { useId: () => 'selector' } : selectorImports(name)).FinishingSelection
    const rows = availability.map(row => ({ ...row, quantity_available: 0, status: 'out_of_stock' }))
    let selected = 'none'
    const render = () => Selector({ value: selected, availability: rows, quantity: '3',
      onChange: value => { selected = value }, onQuantityChange() {} })
    const select = () => render().props.children.find(child => child?.type === 'select')
    const option = () => select().props.children.find(child => child.props.value === family)
    const choose = () => select().props.onChange({ target: { value: family } })
    assert.equal(option().props.disabled, true)
    assert.match(option().props.children, /Out of stock/)
    choose()
    assert.equal(selected, 'none')
    const long = rows.find(row => row.code === family + '_long')
    Object.assign(long, { quantity_available: 3, status: 'available' })
    assert.equal(option().props.disabled, false)
    choose()
    assert.equal(selected, long.code)
    assert.equal(semantics.finishingIssue(rows, selected, '3'), null)
    assert.match(semantics.finishingIssue(rows, selected, '4'), /Only 3/)
    long.status = 'not_available'
    assert.match(semantics.finishingIssue(rows, selected, '1'), /unavailable/)
    assert.equal(semantics.finishingIssue(rows, 'staple', '1'), null)
    assert.match(semantics.finishingSaveError('Finishing is OUT OF STOCK'), /Insufficient/)
  })
}
test('customer paper size determines the exact rate and stock without switching to a stocked sibling', () => {
  for (const paperSize of ['short','a4','a5','long']) {
    const size = paperSize === 'long' ? 'long' : 'short'
    for (const code of semantics.physicalFinishingCodes) {
      assert.equal(semantics.finishingForPaper(code, paperSize), code.replace(/_(short|long)$/, '_' + size))
    }
    const html = renderToStaticMarkup(React.createElement(selector, {
      value: 'none', quantity: '1', paperSize, prices: { folder_short: 6, folder_long: 7 },
      availability: availability.map(row => row.code === 'brown_envelope_' + size
        ? { ...row, status: 'out_of_stock', quantity_available: 0 } : row),
    }))
    assert.match(html, size === 'long' ? /Folder - Long .7 each/ : /Folder - Short .6 each/)
    assert.match(html, /value="brown_envelope" disabled=""/)
  }
})
