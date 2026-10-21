import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import { parseSuperAdminReportCategories, parseSuperAdminReportSelection, superAdminReportCategories, superAdminReportSections } from '../../../lib/super-admin/selective-report-sections.ts'

const ids = superAdminReportSections.map(section => section.id)
const controls = readFileSync('components/super-admin/report-controls.tsx', 'utf8')

test('eight enterprise report categories parse independently of print sections', () => {
  assert.deepEqual(superAdminReportCategories.map(category => category.title), [
    'Full Report', 'Registered Sales', 'Walk-in Sales', 'Service', 'Branch Performance',
    'Inventory Status', 'Inventory Movement', 'Tarpaulin Production',
  ])
  assert.deepEqual(parseSuperAdminReportCategories(undefined), { mode: 'full' })
  assert.deepEqual(parseSuperAdminReportCategories('branch-performance'),
    { mode: 'selected', categories: ['branch-performance'] })
  assert.deepEqual(parseSuperAdminReportCategories(['inventory-movement', 'walk-in-sales']),
    { mode: 'selected', categories: ['walk-in-sales', 'inventory-movement'] })
  for (const invalid of [[], 'unknown', ['service', 'service'], ['full', 'service'], [42]]) {
    assert.deepEqual(parseSuperAdminReportCategories(invalid), { mode: 'invalid' })
  }
})

test('single, multiple, and all eleven sections use canonical order and relevant appendices', () => {
  assert.equal(ids.length, 11)
  assert.deepEqual(parseSuperAdminReportSelection('selected', 'inventory'),
    { mode: 'selected', sections: ['inventory'], appendices: ['D', 'E'] })
  assert.deepEqual(parseSuperAdminReportSelection('selected', ['customers', 'financial', 'inventory']),
    { mode: 'selected', sections: ['financial', 'inventory', 'customers'], appendices: ['A', 'D', 'E', 'H'] })
  const all = parseSuperAdminReportSelection('selected', [...ids].reverse())
  assert.deepEqual(all.sections, ids)
  assert.deepEqual(all.appendices, ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'])
  assert.equal(new Set(all.appendices).size, 8)
})

test('full path and malformed explicit selections remain distinct', () => {
  assert.deepEqual(parseSuperAdminReportSelection(undefined, undefined), { mode: 'full' })
  for (const value of [undefined, [], '', 'unknown', ['inventory', 'inventory'], ['inventory', 'unknown'], [1]]) {
    assert.deepEqual(parseSuperAdminReportSelection('selected', value), { mode: 'invalid' })
  }
  assert.deepEqual(parseSuperAdminReportSelection(undefined, 'inventory'), { mode: 'invalid' })
  assert.deepEqual(parseSuperAdminReportSelection('other', 'inventory'), { mode: 'invalid' })
})

test('selector uses applied branch and all four existing periods while full PDF and CSV stay present', () => {
  assert.match(controls, /name="period" value=\{period\.mode\}/)
  assert.match(controls, /name="branch" value=\{scopeQuery\}/)
  assert.match(controls, /name="from" value=\{period\.startDate\}/)
  assert.match(controls, /name="to" value=\{period\.endDate\}/)
  assert.match(controls, /new FormData\(event\.currentTarget\)\.getAll\('category'\)\.length === 0/)
  assert.match(controls, /superAdminReportCategories\.map/)
  assert.match(controls, /name="mode" value="categories"/)
  assert.match(controls, /href=\{`\/super-admin\/reports\/print\?\$\{periodQuery\}`\}/)
  assert.match(controls, /action="\/super-admin\/reports\/export"/)
  for (const period of ['day', 'week', 'month', 'custom']) assert.match(controls, new RegExp(`value="${period}"`))
})

const require = createRequire(import.meta.url)
const ts = require('typescript')
const React = require('react')
const { renderToStaticMarkup } = require('react-dom/server')
function load(path, resolve = () => ({})) {
  const source = readFileSync(path, 'utf8')
  const code = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  }).outputText
  const testModule = { exports: {} }
  new Function('exports', 'module', 'require', code)(testModule.exports, testModule, resolve)
  return testModule.exports
}
const periods = load('lib/super-admin/reporting-and-export.ts')
const branchId = '00000000-0000-4000-8000-000000000185'
const metrics = {
  branch_count: 1, active_branch_count: 1, orders_received: 0, confirmed_orders: 0,
  completed_orders: 0, collected_revenue: 0, successful_payment_count: 0, average_order_value: 0,
  registered_orders: 0, walk_in_orders: 0, unique_registered_customers: 0, walk_in_customer_visits: 0,
  total_customers_served: 0, released_orders: 0, active_orders: 0, current_standard_queue_count: 0,
  low_stock_items: 0, out_of_stock_items: 0,
}
let cancellationHistory = null
let reconciliationAvailable = true
function reportFor(branch, period) {
  return {
    cancelledOrders: cancellationHistory,
    financialReconciliation: reconciliationAvailable ? { totals: { operating_collections: 0 } } : null,
    report: {
      scope: branch ? 'branch' : 'all_branches', selected_branch_id: branch,
      selected_branch_name: branch ? 'Fixture Branch' : null,
      start_date: period.startDate, end_date: period.endDate, generated_at: '2026-10-12T04:00:00Z', currency: 'PHP',
    },
    branches: [{ id: branchId, name: 'Fixture Branch', address: 'Fixture Address', is_active: true }],
    kpis: metrics,
    order_operations: { current_status_counts: { pending: 0, confirmed: 0, processing: 0, ready_for_claiming: 0, completed: 0 }, peak_ordering_hour: null },
    customer_activity: { unique_registered_customers: 0, walk_in_customer_visits: 0, total_customers_served: 0, registered_customers: [] },
    revenue_payments: {
      collected_revenue: 0, successful_payment_count: 0, average_order_value: 0,
      by_payment_method: { cash: 0, gcash_counter: 0, gcash_online: 0 },
      by_order_type: { registered: 0, walk_in: 0 },
    },
    daily_sales: [], service_performance: [], branch_performance: [], resource_utilization: [], inventory_status: [],
    queue_performance: {
      queue_entries: 0, current_standard_queue_count: 0, average_queue_wait_seconds: null,
      longest_queue_wait_seconds: null, average_job_duration_seconds: null, average_confirmation_to_ready_seconds: null,
      branches: [],
    },
    tarpaulin_production: { orders_received: 0, completed_orders: 0, pieces_received: 0, square_feet_received: 0, branches: [] },
  }
}
const calls = []
let authChecks = 0
const route = load('app/super-admin/reports/print/page.tsx', name => {
  if (name.includes('category-analysis')) return load('lib/reporting/category-analysis.ts')
  if (name.includes('reporting-classification')) return load('lib/payments/reporting-classification.ts')
  if (name === 'react/jsx-runtime') return require(name)
  if (name.includes('components/order/cancelled-orders')) return load('components/order/cancelled-orders.tsx', name => require(name))
  if (name.includes('shop-branding')) return { getPublicShopBranding: async () => ({ shop_name: 'SwiftPress' }) }
  if (name.includes('report-print-control')) return {
    ReportPrintControl: ({ backHref }) => React.createElement('div', { 'data-back': backHref }),
  }
  if (name.includes('auth/super-admin')) return { requireSuperAdmin: async () => { authChecks++ } }
  if (name.includes('reporting-and-export')) return {
    normalizeBranch: periods.normalizeBranch,
    parsePrintableReportPeriod: periods.parsePrintableReportPeriod,
    getSuperAdminReport: async (branch, period) => {
      calls.push({ branch, period })
      return reportFor(branch, period)
    },
  }
  if (name.includes('selective-report-sections')) return { parseSuperAdminReportSelection, parseSuperAdminReportCategories, superAdminReportCategories }
  throw new Error(`Unexpected dependency ${name}`)
})
async function renderPrint(params) {
  return renderToStaticMarkup(await route.default({ searchParams: Promise.resolve(params) }))
}

test('on-screen daily sales keeps order dates and counts when reconciliation is missing', () => {
  const component = load('components/super-admin/reporting-and-export.tsx', name => {
    if (name === 'react/jsx-runtime') return require(name)
  if (name.includes('components/order/cancelled-orders')) return load('components/order/cancelled-orders.tsx', name => require(name))
    if (name.includes('reporting-classification')) return load('lib/payments/reporting-classification.ts')
    if (name.includes('report-section-navigation')) return { ReportSectionNavigation: ({ sales }) => sales }
    if (name.includes('report-controls')) return { ReportControls: () => null }
    if (name.includes('reporting-data-tables')) return { DailySalesTable: () => null, InventoryStatusTable: () => null }
    if (name.includes('stat-card-styles')) return { SUPER_ADMIN_STAT_CARD_SURFACE: '', SUPER_ADMIN_STAT_ICON: '' }
    if (name.includes('status-badge')) return { StatusBadge: ({ children }) => children }
    throw new Error(`Unexpected dependency ${name}`)
  })
  const period = periods.normalizeReportPeriod({ period: 'day' })
  const report = reportFor(null, period)
  report.financialReconciliation = null
  report.daily_sales = [{ date: '2026-10-14', orders_received: 7, successful_payments: 987654, collected_revenue: 11900 }]
  const html = renderToStaticMarkup(React.createElement(component.ReportingAndExport, { shopName: 'SwiftPress', report, period }))
  assert.match(html, /2026-10-14/)
  assert.match(html, /Orders Received<\/th>/)
  assert.match(html, />7<\/td>/)
  assert.match(html, /Temporarily unavailable/)
  assert.doesNotMatch(html, /987654|11,900/)
})

test('missing reconciliation hides financial values in full, section, and category output', async () => {
  reconciliationAvailable = false
  try {
    const full = await renderPrint({ period: 'day' })
    assert.match(full, /Key Findings and Management Analysis/)
    assert.match(full, /Inventory &amp; Resource Utilization/)
    for (const params of [
      { period: 'day', mode: 'selected', section: 'financial' },
      { period: 'day', mode: 'categories', category: 'registered-sales' },
    ]) {
      const html = await renderPrint(params)
      assert.match(html, /Temporarily unavailable/)
      assert.doesNotMatch(html, /₱0\.00/)
    }
    assert.match(full, /Temporarily unavailable/)
    assert.doesNotMatch(full, /₱0\.00/)
  } finally { reconciliationAvailable = true }
})
for (const [label, params] of [
  ['missing period', {}],
  ['conflicting predefined dates', { period: 'day', from: '2026-10-01', to: '2026-10-02' }],
  ['unsupported period', { period: 'quarter' }],
  ['incomplete custom range', { period: 'custom', from: '2026-10-01' }],
  ['malformed custom range', { period: 'custom', from: '2026-02-30', to: '2026-03-01' }],
  ['reversed custom range', { period: 'custom', from: '2026-10-02', to: '2026-10-01' }],
]) {
  test(`${label} renders unavailable for full and selective print without reading report`, async () => {
    for (const selection of [{}, { mode: 'selected', section: 'financial' }]) {
      calls.length = 0
      const priorAuth = authChecks
      const html = await renderPrint({ ...params, ...selection })
      assert.equal(authChecks, priorAuth + 1)
      assert.equal(calls.length, 0)
      assert.match(html, /Report unavailable/)
      assert.doesNotMatch(html, /staff-formal-report/)
    }
  })
}
test('valid predefined periods render full and selective reports in global scope', async () => {
  for (const period of ['day', 'week', 'month']) {
    for (const selection of [{}, { mode: 'selected', section: 'financial' }]) {
      calls.length = 0
      const html = await renderPrint({ period, ...selection })
      assert.equal(calls.length, 1)
      assert.equal(calls[0].branch, null)
      assert.equal(calls[0].period.mode, period)
      assert.match(html, /staff-formal-report/)
      assert.match(html, /All branches/)
      assert.match(html, /Financial Performance/)
      if (selection.mode === 'selected') assert.doesNotMatch(html, /Inventory &amp; Resource Utilization/)
      else assert.match(html, /Inventory &amp; Resource Utilization/)
    }
  }
})
test('valid custom range renders full and selective reports for the selected branch', async () => {
  for (const selection of [{}, { mode: 'selected', section: 'inventory' }]) {
    calls.length = 0
    const html = await renderPrint({
      period: 'custom', from: '2026-10-01', to: '2026-10-02', branch: branchId, ...selection,
    })
    assert.equal(calls.length, 1)
    assert.equal(calls[0].branch, branchId)
    assert.deepEqual(calls[0].period, {
      mode: 'custom', startDate: '2026-10-01', endDate: '2026-10-02',
    })
    assert.match(html, /staff-formal-report/)
    assert.match(html, /Fixture Branch/)
    assert.match(html, /Inventory &amp; Resource Utilization/)
    if (selection.mode === 'selected') assert.doesNotMatch(html, /Financial Performance/)
  }
})

test('each Super Admin category renders under the selected branch without changing financial totals', async () => {
  for (const category of superAdminReportCategories.slice(1)) {
    calls.length = 0
    const html = await renderPrint({ mode: 'categories', category: category.id,
      period: 'custom', from: '2026-10-01', to: '2026-10-02', branch: branchId })
    assert.equal(calls.length, 1)
    assert.equal(calls[0].branch, branchId)
    assert.match(html, /Fixture Branch/)
    assert.match(html, new RegExp(category.title))
    for (const heading of ['EXECUTIVE SUMMARY', '1. INTRODUCTION AND REPORT PURPOSE', '2. KEY FINDINGS AND MANAGEMENT ANALYSIS']) assert.equal(html.split(heading).length - 1, 1)
  }
  const registered = await renderPrint({ mode: 'categories', category: 'registered-sales', period: 'day' })
  assert.match(registered, /Registered Sales/)
  assert.match(registered, /₱0\.00/)
  assert.doesNotMatch(registered, /Walk-in Sales/)
})

test('combined categories, default full report, and malformed category requests retain scope checks', async () => {
  const combined = await renderPrint({ mode: 'categories', category: ['inventory-movement', 'walk-in-sales', 'service'], period: 'day' })
  assert.ok(combined.indexOf('Walk-in Sales') < combined.indexOf('Service'))
  assert.ok(combined.indexOf('Service') < combined.indexOf('Inventory Movement'))
  assert.match(combined, /All branches/)
  for (const heading of ['EXECUTIVE SUMMARY', '1. INTRODUCTION AND REPORT PURPOSE', '2. KEY FINDINGS AND MANAGEMENT ANALYSIS']) assert.equal(combined.split(heading).length - 1, 1)
  assert.match(await renderPrint({ mode: 'categories', category: 'full', period: 'day' }), /Executive Summary/)
  for (const category of [undefined, 'unknown', ['service', 'service'], ['full', 'service']]) {
    calls.length = 0
    assert.match(await renderPrint({ mode: 'categories', category, period: 'day' }), /Invalid report selection/)
    assert.equal(calls.length, 0)
  }
})

test('category print rejects invalid branch and date inputs before reading the report', async () => {
  for (const input of [{ branch: 'invalid', period: 'day' },
    { period: 'custom', from: '2026-02-30', to: '2026-03-01' }]) {
    calls.length = 0
    assert.match(await renderPrint({ mode: 'categories', category: 'service', ...input }), /Report unavailable/)
    assert.equal(calls.length, 0)
  }
})

test('Full Super Admin print preserves cancellation history in all-branch and branch scopes', async () => {
  cancellationHistory = { total_count: 1, items: [{ order_id: 'cancelled-fixture',
    order_reference: 'CANCELLED-SUPER-FIXTURE', customer_display_name: 'Fixture Customer',
    closed_at: '2026-10-01T03:00:00Z', closure_reason: 'Fixture cancellation reason', branch_name: 'Fixture Branch' }] }
  try {
    for (const branch of [undefined, branchId]) {
      const html = await renderPrint({ period: 'day', branch })
      assert.match(html, /CANCELLED-SUPER-FIXTURE/)
      assert.match(html, /Fixture cancellation reason/)
      assert.equal(html.includes('<th scope="col" class="p-2 font-semibold">Branch</th>'), branch === undefined)
    }
    assert.doesNotMatch(await renderPrint({ period: 'day', mode: 'categories', category: 'inventory-status' }), /CANCELLED-SUPER-FIXTURE/)
  } finally { cancellationHistory = null }
})


test('all enterprise categories have one opening narrative and retain detail order', async () => {
  const categories = superAdminReportCategories.slice(1)
  const html = await renderPrint({ mode: 'categories', category: categories.map(category => category.id), period: 'day' })
  for (const heading of ['EXECUTIVE SUMMARY', '1. INTRODUCTION AND REPORT PURPOSE', '2. KEY FINDINGS AND MANAGEMENT ANALYSIS']) {
    assert.equal(html.split(heading).length - 1, 1)
  }
  categories.forEach((category, index) => assert.ok(html.includes(`${index + 3}. ${category.title}`)))
  assert.ok(html.indexOf('2. KEY FINDINGS AND MANAGEMENT ANALYSIS') < html.indexOf('3. Registered Sales'))
  for (const label of ['Registered Sales summary', 'Walk-in Sales summary', 'Service performance', 'Branch performance', 'Inventory status', 'Inventory movement', 'Tarpaulin production']) {
    assert.ok(html.includes(`aria-label="${label}"`), label)
  }
})
