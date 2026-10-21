import assert from 'node:assert/strict'
import test from 'node:test'
import { selectedReportAnalysis } from './category-analysis.ts'

function branch() {
  return {
    financialReconciliation: {},
    report: { branchName: 'Assigned Branch', startDate: '2026-10-01', endDate: '2026-10-02' },
    kpis: { registeredOrders: 3, walkInOrders: 7, ordersReceived: 10, completedOrders: 2 },
    revenuePayments: { byOrderType: { registered: 20, walkIn: 80 } },
    servicePerformance: [{ serviceDisplayName: 'Mono', ordersReceived: 6, completedOrders: 2 }, { serviceDisplayName: 'Photo', ordersReceived: 4, completedOrders: 0 }],
    inventoryStatus: [{ stockStatus: 'out_of_stock' }, { stockStatus: 'low_stock' }, { stockStatus: 'in_stock' }],
    resourceUtilization: [{ itemCode: 'black_ink', transactionCount: 2, netMovement: -0.5, automaticConsumption: 0.5 },
      { itemCode: 'paper', transactionCount: 1, netMovement: 20, automaticConsumption: 0 }],
    tarpaulinProduction: { ordersReceived: 2, completedOrders: 1, piecesReceived: 4, squareFeetReceived: 40 },
  }
}
function enterprise() {
  const b = branch()
  return {
    financialReconciliation: {},
    report: { scope: 'all_branches', selected_branch_name: null, start_date: b.report.startDate, end_date: b.report.endDate },
    kpis: { registered_orders: 3, walk_in_orders: 7 },
    revenue_payments: { by_order_type: { registered: 20, walk_in: 80 } },
    service_performance: b.servicePerformance.map(row => ({ service_display_name: row.serviceDisplayName, orders_received: row.ordersReceived, completed_orders: row.completedOrders })),
    branch_performance: [{ branch_name: 'Branch A', orders_received: 7, completed_orders: 1 }, { branch_name: 'Branch B', orders_received: 3, completed_orders: 1 }],
    inventory_status: b.inventoryStatus.map(row => ({ stock_status: row.stockStatus })),
    resource_utilization: b.resourceUtilization.map(row => ({ item_code: row.itemCode, transaction_count: row.transactionCount, net_movement: row.netMovement, automatic_consumption: row.automaticConsumption })),
    tarpaulin_production: { orders_received: 2, completed_orders: 1, pieces_received: 4, square_feet_received: 40 },
  }
}
const categories = ['registered-sales', 'walk-in-sales', 'service', 'branch-performance', 'inventory-status', 'inventory-movement', 'tarpaulin-production']
const money = value => `PHP ${value.toFixed(2)}`
const text = analysis => `${analysis.summary} ${analysis.introduction} ${analysis.findings.join(' ')}`

for (const [role, make] of [['Branch Admin', branch], ['Super Admin', enterprise]]) {
  test(`${role}: each selected subject has substantive content and excludes unselected analysis`, () => {
    for (const category of categories) {
      const analysis = selectedReportAnalysis([category], make(), money)
      assert.ok(analysis.summary && analysis.introduction && analysis.findings.length)
      assert.match(analysis.introduction, /2026-10-01 to 2026-10-02, inclusive \(Asia\/Manila\)/)
      if (category !== 'service') assert.doesNotMatch(text(analysis), /Mono|Photo/)
      if (category !== 'tarpaulin-production') assert.doesNotMatch(text(analysis), /40 square feet/)
      if (category !== 'inventory-status') assert.doesNotMatch(text(analysis), /66.7%/)
    }
  })
  test(`${role}: combined sales compare compatible order and revenue shares separately`, () => {
    const analysis = selectedReportAnalysis(['registered-sales', 'walk-in-sales'], make(), money)
    assert.match(analysis.summary, /30%.*70%.*10 orders/)
    const findings = analysis.findings.join(' ')
    assert.match(findings, /PHP 20.00.*PHP 80.00/)
    assert.match(findings, /20% and 80%/)
    assert.match(findings, /no payment-per-received-order average is inferred/)
    assert.equal(analysis.findings.length, 2)
    assert.doesNotMatch(text(analysis), /Tarpaulin|replenishment|Mono|Photo/)
  })
  test(`${role}: financial unavailability suppresses values and revenue proportions`, () => {
    const report = make(); report.financialReconciliation = null
    for (const chosen of [['registered-sales'], ['walk-in-sales'], ['registered-sales', 'walk-in-sales']]) {
      const analysis = selectedReportAnalysis(chosen, report, () => { throw new Error('Unavailable revenue reached formatter') })
      assert.match(text(analysis), /Temporarily unavailable/)
      assert.doesNotMatch(text(analysis), /PHP|20%|80%/)
    }
  })
  test(`${role}: zero sales do not divide by zero or imply poor performance`, () => {
    const report = make()
    if (role === 'Branch Admin') { report.kpis.registeredOrders = 0; report.kpis.walkInOrders = 0; report.revenuePayments.byOrderType = { registered: 0, walkIn: 0 } }
    else { report.kpis.registered_orders = 0; report.kpis.walk_in_orders = 0; report.revenue_payments.by_order_type = { registered: 0, walk_in: 0 } }
    const output = text(selectedReportAnalysis(['registered-sales', 'walk-in-sales'], report, money))
    assert.match(output, /Neither channel recorded/)
    assert.match(output, /revenue shares are undefined/)
    assert.doesNotMatch(output, /NaN|Infinity|\d+%/)
  })
  test(`${role}: mixed/all selections preserve snapshot distinctions and deterministic output`, () => {
    const report = make(); const before = structuredClone(report)
    const mixed = selectedReportAnalysis(['registered-sales', 'inventory-status'], report, money)
    assert.match(mixed.introduction, /Registered Sales and Inventory Status/)
    assert.doesNotMatch(text(mixed), /Walk-in|Tarpaulin|movement pattern/i)
    const all = selectedReportAnalysis(categories, report, money)
    assert.match(all.findings.join(' '), /do not establish opening balances or the cause/)
    assert.match(all.findings.join(' '), /provisional material estimate/)
    assert.match(all.findings.join(' '), /no completion rate is inferred/)
    assert.deepEqual(all, selectedReportAnalysis(categories, structuredClone(report), money))
    assert.deepEqual(report, before)
  })
}

test('service and branch activity use comparable intake, including ties and empty data', () => {
  const report = enterprise()
  const analysis = selectedReportAnalysis(['service', 'branch-performance'], report, money)
  assert.match(analysis.findings.join(' '), /Mono.*60%/)
  assert.match(analysis.findings.join(' '), /Branch A.*70%/)
  report.service_performance[1].orders_received = 6
  assert.match(selectedReportAnalysis(['service'], report, money).findings[0], /Mono and Photo share.*50%/)
  report.service_performance = []; report.branch_performance = []; report.inventory_status = []; report.resource_utilization = []
  const empty = text(selectedReportAnalysis(['service', 'branch-performance', 'inventory-status', 'inventory-movement'], report, money))
  assert.match(empty, /No service activity summaries were returned/)
  assert.match(empty, /No branch activity summaries were returned/)
  assert.match(empty, /availability cannot be assessed/)
  assert.doesNotMatch(empty, /NaN|Infinity|0 orders received/)
})

test('scope adapters retain assigned/selected/all-branches scope', () => {
  assert.match(selectedReportAnalysis(['service'], branch(), money).introduction, /Assigned Branch/)
  const report = enterprise()
  assert.match(selectedReportAnalysis(['service'], report, money).introduction, /All branches/)
  report.report.scope = 'branch'; report.report.selected_branch_name = 'Selected Branch'
  assert.match(selectedReportAnalysis(['service'], report, money).introduction, /Selected Branch/)
  assert.doesNotMatch(selectedReportAnalysis(['service'], report, money).introduction, /All branches/)
})

test('invalid or absent selections fail closed', () => {
  for (const chosen of [[], ['service', 'service'], ['full'], ['__proto__']]) assert.throws(() => selectedReportAnalysis(chosen, branch(), money), /valid selected-category list/)
})
