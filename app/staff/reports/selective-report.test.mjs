import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'

const require = createRequire(import.meta.url)
function load(path, resolve = () => ({})) {
  const source = readFileSync(path, 'utf8')
  const code = ts.transpileModule(source, { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX,
  } }).outputText
  const testModule = { exports: {} }
  new Function('exports', 'module', 'require', code)(testModule.exports, testModule, resolve)
  return testModule.exports
}

const selection = load('lib/staff/selective-report-sections.ts')
const all = selection.reportSections.map(section => section.id)
test('eight report categories are independent of legacy print sections', () => {
  assert.deepEqual(selection.reportCategories.map(category => category.title), [
    'Full Report', 'Registered Sales', 'Walk-in Sales', 'Service', 'Branch Performance',
    'Inventory Status', 'Inventory Movement', 'Tarpaulin Production',
  ])
  assert.deepEqual(selection.parseReportCategories(undefined), { mode: 'full' })
  assert.deepEqual(selection.parseReportCategories('inventory-status'),
    { mode: 'selected', categories: ['inventory-status'] })
  assert.deepEqual(selection.parseReportCategories(['inventory-movement', 'registered-sales']),
    { mode: 'selected', categories: ['registered-sales', 'inventory-movement'] })
  for (const invalid of [[], 'unknown', ['service', 'service'], ['full', 'service'], [42]]) {
    assert.deepEqual(selection.parseReportCategories(invalid), { mode: 'invalid' })
  }
})
test('selection validates one, many, all, malformed, duplicate and unknown IDs', () => {
  assert.deepEqual(selection.parseReportSelection(undefined, undefined), { mode: 'full' })
  assert.deepEqual(selection.parseReportSelection('selected', 'resources'), { mode: 'selected', sections: ['resources'] })
  assert.deepEqual(selection.parseReportSelection('selected', ['tarpaulin', 'revenue', 'resources']),
    { mode: 'selected', sections: ['revenue', 'resources', 'tarpaulin'] })
  assert.deepEqual(selection.parseReportSelection('selected', [...all].reverse()).sections, all)
  for (const value of [undefined, [], '', 'unknown', ['kpis', 'kpis'], ['kpis', 'unknown'], [42]]) {
    assert.equal(selection.parseReportSelection('selected', value).mode, 'invalid')
  }
  assert.equal(selection.parseReportSelection('other', 'kpis').mode, 'invalid')
  assert.equal(selection.parseReportSelection(undefined, 'kpis').mode, 'invalid')
})

const report = {
  financialReconciliation: { totals: { operating_collections: 12 } },
  report: { branchName: 'Fixture Branch', branchAddress: 'Fixture Address', startDate: '2026-10-01', endDate: '2026-10-02', generatedAt: '2026-10-02T04:00:00Z' },
  kpis: { ordersReceived: 2, confirmedOrders: 2, completedOrders: 1, releasedOrders: 1, activeOrders: 1,
    currentQueueCount: 0, lowStockItems: 0, collectedRevenue: 12, successfulPaymentCount: 1, averageOrderValue: 12,
    registeredOrders: 1, walkInOrders: 1, totalCustomersServed: 2, uniqueRegisteredCustomers: 1, walkInCustomerVisits: 1 },
  orderOperations: { currentStatusCounts: { pending: 0, confirmed: 1, processing: 0, readyForClaiming: 0, completed: 1 }, peakOrderingHour: null },
  customerActivity: { totalCustomersServed: 2, uniqueRegisteredCustomers: 1, walkInCustomerVisits: 1 },
  revenuePayments: { collectedRevenue: 12, successfulPaymentCount: 1, averageOrderValue: 12,
    byPaymentMethod: { cash: 12, gcashCounter: 0, gcashOnline: 0 }, byOrderType: { registered: 12, walkIn: 0 } },
  dailySales: [{ date: '2026-10-01', ordersReceived: 2, successfulPayments: 1, collectedRevenue: 12 }],
  servicePerformance: [{ serviceCode: 'bw_print', serviceDisplayName: 'B&W Print', ordersReceived: 2, completedOrders: 1,
    collectedRevenue: 12, percentageOfOrders: 100, outputQuantity: 4, outputUnit: 'pages', successfulPayments: 1, averageOrderValue: 12 }],
  resourceUtilization: [{ itemCode: 'paper', itemDisplayName: 'Paper', baseUnit: 'sheet', manualRestock: 0,
    manualAdjustment: 0, systemAdjustment: 0, transferDispatch: 4, transferReceipt: 5, transferReturn: 6,
    automaticConsumption: 0, netMovement: 0, consumptionInReportingUnit: null, reportingUnit: null, transactionCount: 0 }],
  inventoryStatus: [{ itemCode: 'paper', itemDisplayName: 'Paper', baseUnit: 'sheet', reportingUnit: null,
    quantityOnHand: 8, minimumThreshold: 1, stockStatus: 'in_stock' }],
  queuePerformance: { queueEntries: 0, currentQueueCount: 0, averageQueueWaitSeconds: null, longestQueueWaitSeconds: null,
    averageJobDurationSeconds: null, averageConfirmationToReadySeconds: null },
  tarpaulinProduction: { ordersReceived: 0, completedOrders: 0, piecesReceived: 0, squareFeetReceived: 0 },
}
let reads = 0
let receivedPeriod
let resolvedPeriod
const periods = load('lib/staff/branch-admin-reports.ts')
const page = load('app/staff/reports/page.tsx', name => {
  if (name.includes('category-analysis')) return load('lib/reporting/category-analysis.ts')
  if (name.includes('reporting-classification')) return load('lib/payments/reporting-classification.ts')
  if (name === 'react/jsx-runtime') return require(name)
  if (name === '@/components/layout/screen-preview') return { RememberSummary: () => null }
  if (name.includes('components/order/cancelled-orders')) return load('components/order/cancelled-orders.tsx', name => require(name))
  if (name === '@/web/link' || name === '@/web/form') return { default: ({ children, ...props }) => React.createElement('a', props, children) }
  if (name.includes('inventory-status-table')) return { default: () => null }
  if (name.includes('custom-range-panel')) return { CustomRangePanel: () => null }
  if (name.includes('selective-export-control')) return { SelectiveExportControl: () => null }
  if (name.includes('shop-branding')) return { getPublicShopBranding: async () => ({ shop_name: 'SwiftPress' }) }
  if (name.includes('branch-admin-workspace')) return { getBranchAdminContext: async () => ({ displayName: 'Admin' }) }
  if (name.includes('branch-admin-reports')) return {
    normalizeReportPeriod: input => { receivedPeriod = input; resolvedPeriod = periods.normalizeReportPeriod(input); return resolvedPeriod },
    parsePrintableReportPeriod: input => { receivedPeriod = input; resolvedPeriod = periods.parsePrintableReportPeriod(input); return resolvedPeriod },
    getBranchAdminReport: async () => { reads++; return report },
  }
  if (name.includes('selective-report-sections')) return selection
  if (name.includes('print-report-control')) return { PrintReportControl: ({ title }) => React.createElement('div', { 'data-title': title }) }
  return {}
})
async function renderPrint(sectionIds, mode = 'selected') {
  const params = { mode, section: sectionIds, period: 'custom', from: '2026-10-01', to: '2026-10-02' }
  return renderToStaticMarkup(await page.BranchReportView({ searchParams: Promise.resolve(params), printMode: true }))
}
async function renderPrintParams(params) {
  return renderToStaticMarkup(await page.BranchReportView({ searchParams: Promise.resolve(params), printMode: true }))
}

test('missing reconciliation hides financial values in full, section, and category output', async () => {
  const original = report.financialReconciliation
  report.financialReconciliation = null
  try {
    const full = await renderPrintParams({ period: 'custom', from: '2026-10-01', to: '2026-10-02' })
    assert.match(full, /Key Findings and Management Analysis/)
    assert.match(full, /Inventory &amp; Resource Utilization/)
    for (const html of [
      full,
      await renderPrint('revenue'),
      await renderPrintParams({ mode: 'categories', category: 'registered-sales', period: 'custom', from: '2026-10-01', to: '2026-10-02' }),
    ]) {
      assert.match(html, /Temporarily unavailable/)
      assert.doesNotMatch(html, /₱12\.00/)
    }
  } finally { report.financialReconciliation = original }
})
for (const [label, dates] of [
  ['invalid custom date', { period: 'custom', from: '2026-02-30', to: '2026-03-01' }],
  ['reversed custom date range', { period: 'custom', from: '2026-10-02', to: '2026-10-01' }],
  ['missing custom date', { period: 'custom', from: '2026-10-01' }],
  ['unsupported period', { period: 'quarter' }],
  ['missing period', {}],
  ['conflicting predefined dates', { period: 'day', from: '2026-10-01', to: '2026-10-02' }],
]) {
  test(`${label} cannot print a full or selected report or fall back to current month`, async () => {
    for (const selection of [{}, { mode: 'selected', section: 'resources' }]) {
      reads = 0
      const html = await renderPrintParams({ ...dates, ...selection })
      assert.equal(resolvedPeriod, null)
      assert.equal(reads, 0)
      assert.match(html, /Report unavailable/)
      assert.match(html, /reporting period is invalid/i)
      assert.doesNotMatch(html, /staff-report-document|Print \/ Save as PDF/)
    }
  })
}
test('valid custom range prints both modes with its requested dates', async () => {
  for (const selection of [{}, { mode: 'selected', section: 'resources' }]) {
    reads = 0
    const html = await renderPrintParams({ period: 'custom', from: '2026-10-01', to: '2026-10-02', ...selection })
    assert.equal(reads, 1)
    assert.deepEqual(resolvedPeriod, {
      mode: 'custom', startDate: '2026-10-01', endDate: '2026-10-02', customRangeInvalid: false,
    })
    assert.match(html, /staff-report-document/)
  }
})
test('valid predefined periods print both modes without a date fallback', async () => {
  for (const period of ['day', 'week', 'month']) {
    for (const selection of [{}, { mode: 'selected', section: 'resources' }]) {
      reads = 0
      const html = await renderPrintParams({ period, ...selection })
      assert.equal(reads, 1)
      assert.equal(resolvedPeriod.mode, period)
      assert.equal(resolvedPeriod.customRangeInvalid, false)
      assert.match(html, /staff-report-document/)
    }
  }
})
test('single section renders its detail once, excludes other sections, and uses protected report loader', async () => {
  reads = 0
  const html = await renderPrint('resources')
  assert.equal(reads, 1)
  assert.deepEqual(receivedPeriod, { period: 'custom', from: '2026-10-01', to: '2026-10-02' })
  assert.match(html, /6\. Resource Utilization/)
  assert.match(html, /Restocked.*Adjustment.*System Adjustment.*Transfer Dispatch.*Transfer Receipt.*Transfer Return.*Consumption.*Net movement/)
  assert.match(html, /staff-inventory-movement-table/)
  assert.match(html, /<td>4<\/td><td>5<\/td><td>6<\/td>/)
  assert.equal((html.match(/<h2>Inventory Movements<\/h2>/g) ?? []).length, 1)
  assert.doesNotMatch(html, /7\. Inventory Status|Inventory Status Detail|4\. Revenue &amp; Payments/)
})
test('multiple and all selections render in established order with each associated detail once', async () => {
  const html = await renderPrint(['inventory', 'revenue', 'resources', 'services'])
  for (const heading of ['4. Revenue &amp; Payments', '5. Service Performance', '6. Resource Utilization', '7. Inventory Status']) {
    assert.match(html, new RegExp(heading.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')))
  }
  assert.ok(html.indexOf('4. Revenue') < html.indexOf('5. Service'))
  assert.ok(html.indexOf('5. Service') < html.indexOf('6. Resource'))
  assert.ok(html.indexOf('6. Resource') < html.indexOf('7. Inventory'))
  for (const detail of ['Daily Sales', 'Service Detail', 'Inventory Movements', 'Inventory Status Detail']) {
    assert.equal((html.match(new RegExp(`<h2>${detail}<\\/h2>`, 'g')) ?? []).length, 1)
  }
  const entire = await renderPrint([...all].reverse())
  for (let number = 1; number <= 10; number++) assert.match(entire, new RegExp(`${number}\\. `))
  assert.equal((entire.match(/<h2>Inventory Movements<\/h2>/g) ?? []).length, 1)
})
test('empty movement state, invalid request, and original full print behavior remain distinct', async () => {
  const prior = report.resourceUtilization
  report.resourceUtilization = []
  try { assert.match(await renderPrint('resources'), /No inventory movements were recorded/) }
  finally { report.resourceUtilization = prior }
  reads = 0
  assert.match(await renderPrint(['kpis', 'kpis']), /Invalid report selection/)
  assert.equal(reads, 0)
  const full = renderToStaticMarkup(await page.BranchReportView({ searchParams: Promise.resolve({ period: 'custom', from: '2026-10-01', to: '2026-10-02' }), printMode: true }))
  assert.match(full, /Executive Summary/)
  assert.match(full, /Appendix A — Daily Sales/)
  assert.doesNotMatch(full, /Selected Branch Report Sections/)
})

const control = load('app/staff/reports/selective-export-control.tsx', name =>
  name === 'react' || name === 'react/jsx-runtime' ? require(name) : name.includes('selective-report-sections') ? selection : {})
test('category form targets the existing print route with dates and eight choices', () => {
  const html = renderToStaticMarkup(React.createElement(control.SelectiveExportControl, { from: '2026-10-01', to: '2026-10-02' }))
  assert.match(html, /action="\/staff\/reports\/print"/)
  assert.match(html, /name="mode" value="categories"/)
  assert.match(html, /name="from" value="2026-10-01"/)
  assert.match(html, /name="to" value="2026-10-02"/)
  assert.equal((html.match(/type="checkbox"/g) ?? []).length, 8)
  assert.match(html, /name="category" checked="" value="full"/)
})

async function renderCategories(category, extra = {}) {
  return renderPrintParams({ mode: 'categories', category, period: 'custom', from: '2026-10-01', to: '2026-10-02', ...extra })
}

test('every Branch Admin category renders from the assigned-branch payload only', async () => {
  for (const category of selection.reportCategories.slice(1)) {
    reads = 0
    const html = await renderCategories(category.id)
    assert.equal(reads, 1)
    for (const heading of ['EXECUTIVE SUMMARY', '1. INTRODUCTION AND REPORT PURPOSE', '2. KEY FINDINGS AND MANAGEMENT ANALYSIS']) assert.equal(html.split(heading).length - 1, 1)
    assert.match(html, /Fixture Branch/)
    assert.match(html, new RegExp(category.title.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')))
    assert.equal((html.match(/staff-formal-section/g) ?? []).length >= 1, true)
  }
  assert.match(await renderCategories('registered-sales'), /1.*₱12\.00/s)
  assert.match(await renderCategories('walk-in-sales'), /1.*₱0\.00/s)
  assert.doesNotMatch(await renderCategories('inventory-status'), /Inventory movement/)
  assert.doesNotMatch(await renderCategories('inventory-movement'), /Current snapshot at report generation/)
})

test('multiple categories stay in registry order and malformed inputs fail before report loading', async () => {
  const html = await renderCategories(['inventory-movement', 'registered-sales', 'service'])
  assert.ok(html.indexOf('Registered Sales') < html.indexOf('Service'))
  assert.ok(html.indexOf('Service') < html.indexOf('Inventory Movement'))
  assert.equal((html.match(/Selected Branch Report Categories/g) ?? []).length, 1)
  for (const heading of ['EXECUTIVE SUMMARY', '1. INTRODUCTION AND REPORT PURPOSE', '2. KEY FINDINGS AND MANAGEMENT ANALYSIS']) assert.equal(html.split(heading).length - 1, 1)
  for (const extra of [{ category: ['service', 'service'] }, { category: 'unknown' }, { category: undefined },
    { category: 'service', section: 'revenue' }]) {
    reads = 0
    assert.match(await renderCategories(extra.category, extra), /Invalid report selection/)
    assert.equal(reads, 0)
  }
  assert.match(await renderCategories('full'), /Executive Summary/)
})

test('category print rejects an invalid date before reading the branch report', async () => {
  reads = 0
  const html = await renderCategories('service', { from: '2026-02-30' })
  assert.match(html, /Report unavailable/)
  assert.equal(reads, 0)
})

test('Full Report includes cancellation history in normal and print views; selected categories stay selective', async () => {
  report.cancelledOrders = { total_count: 1, items: [{ order_id: 'cancelled-fixture',
    order_reference: 'CANCELLED-BRANCH-FIXTURE', customer_display_name: 'Fixture Customer',
    closed_at: '2026-10-01T03:00:00Z', closure_reason: 'Fixture cancellation reason', branch_name: 'Fixture Branch' }] }
  try {
    for (const printMode of [false, true]) {
      const html = renderToStaticMarkup(await page.BranchReportView({ searchParams: Promise.resolve({ period: 'day' }), printMode }))
      assert.match(html, /CANCELLED-BRANCH-FIXTURE/)
      assert.match(html, /Fixture cancellation reason/)
      assert.match(html, /Cancelled Orders/)
    }
    assert.doesNotMatch(await renderPrintParams({ period: 'day', mode: 'categories', category: 'inventory-status' }), /CANCELLED-BRANCH-FIXTURE/)
  } finally { delete report.cancelledOrders }
})


test('category narratives handle empty data and zero intake without inventing performance', async () => {
  const prior = { services: report.servicePerformance, movements: report.resourceUtilization, stock: report.inventoryStatus }
  report.servicePerformance = []; report.resourceUtilization = []; report.inventoryStatus = []
  try {
    assert.match(await renderCategories('service'), /No service activity summaries were returned/)
    assert.match(await renderCategories('inventory-movement'), /No inventory movement summaries were returned/)
    assert.match(await renderCategories('inventory-status'), /No current inventory balances were returned/)
    assert.match(await renderCategories('tarpaulin-production'), /Zero intake alone does not indicate poor performance/)
  } finally { report.servicePerformance = prior.services; report.resourceUtilization = prior.movements; report.inventoryStatus = prior.stock }
})


test('all seven categories have one opening narrative before unchanged detail tables', async () => {
  const categories = selection.reportCategories.slice(1)
  const html = await renderCategories(categories.map(category => category.id))
  for (const heading of ['EXECUTIVE SUMMARY', '1. INTRODUCTION AND REPORT PURPOSE', '2. KEY FINDINGS AND MANAGEMENT ANALYSIS']) {
    assert.equal(html.split(heading).length - 1, 1)
  }
  categories.forEach((category, index) => assert.ok(html.includes(`${index + 3}. ${category.title}`)))
  assert.ok(html.indexOf('2. KEY FINDINGS AND MANAGEMENT ANALYSIS') < html.indexOf('3. Registered Sales'))
  for (const label of ['Registered Sales summary', 'Walk-in Sales summary', 'Service performance', 'Branch performance summary', 'Inventory status', 'Inventory movement', 'Tarpaulin production']) {
    assert.ok(html.includes(`aria-label="${label}"`), label)
  }
})
