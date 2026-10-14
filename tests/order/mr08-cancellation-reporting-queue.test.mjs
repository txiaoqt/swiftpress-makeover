import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import ts from 'typescript'
import { parseReceiptReconciliation, collectionLabel } from '../../lib/payments/reporting-classification.ts'

const fixture = JSON.parse(readFileSync(new URL('./fixtures/mr08-report-v2.json', import.meta.url), 'utf8'))
const url = code => 'data:text/javascript;base64,' + Buffer.from(code).toString('base64')
const auth = url('export async function requireBranchAdmin(){return {supabase:globalThis.__mr08Client}} export async function requireSuperAdmin(){return {supabase:globalThis.__mr08Client}}')
const classification = new URL('../../lib/payments/reporting-classification.ts', import.meta.url).href
const compile = (path, replacements = {}, extra = '') => {
  let source = readFileSync(new URL(path, import.meta.url), 'utf8').replace("import 'server-only'", '')
  for (const [key, value] of Object.entries(replacements)) source = source.replaceAll("'" + key + "'", JSON.stringify(value))
  return url(ts.transpileModule(source + extra, { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText)
}
const { parseBranchAdminReport } = await import(compile('../../lib/staff/branch-admin-reports.ts', { '../auth/branch-admin': auth, '../payments/reporting-classification': classification }))
const superUrl = compile('../../lib/super-admin/reporting-and-export.ts', { '../auth/super-admin': auth, '../payments/reporting-classification': classification })
const { parseSuperAdminReport } = await import(superUrl)
const { getBranchOrders, normalizeStatus, CancellationContractUnavailableError } = await import(compile('../../lib/staff/branch-admin-workspace.ts', { '../auth/branch-admin': auth, react: url('export function cache(fn){return fn}') }))
const { dataFor, GET } = await import(compile('../../app/super-admin/reports/export/route.ts', {
  '../../../../lib/auth/super-admin': auth, '../../../../lib/super-admin/reporting-and-export': superUrl, '../../../../lib/payments/reporting-classification': classification,
}, '\nexport { dataFor };'))
const clone = value => structuredClone(value)

test('actual SQL responses parse through both role readers with matching operating and gross definitions', () => {
  const branch = parseBranchAdminReport(fixture.day14)
  const admin = parseSuperAdminReport(fixture.superDay)
  assert.ok(branch)
  assert.deepEqual(branch.financialReconciliation, admin.financialReconciliation)
  assert.equal(branch.kpis.collectedRevenue, 10)
  assert.equal(branch.financialReconciliation.totals.gross_verified_receipts, 32)
  assert.equal(collectionLabel(branch.financialReconciliation), 'Operating Collections')
})
test('isolated Test 220 receipt parses without inventing an order or legitimate settlement', () => {
  const report = parseBranchAdminReport(fixture.day15)
  assert.ok(report)
  const { totals } = report.financialReconciliation
  assert.equal(totals.operating_collections, 0)
  assert.equal(totals.cancelled_order_receipts, 0)
  assert.equal(totals.other_verified_receipts, 33.01)
  assert.equal(totals.gross_verified_receipts, 33.01)
  assert.equal(totals.submission_only_exceptional, 33.01)
})
test('exact legacy shapes remain readable with explicit gross classification; missing classification is never zero', () => {
  for (const [value, parse] of [[fixture.day14, parseBranchAdminReport], [fixture.superDay, parseSuperAdminReport]]) {
    const legacy = clone(value)
    delete legacy.reporting_contract_version; delete legacy.financial_reconciliation
    const report = parse(legacy)
    assert.equal(report.financialReconciliation, null)
    assert.equal(collectionLabel(report.financialReconciliation), 'Legacy Gross Verified Receipts')
  }
})
test('unknown versions, missing categories, unknown fields, bad centavos and unbalanced partitions fail closed', () => {
  const mutations = [
    value => { value.reporting_contract_version = 3 },
    value => { delete value.financial_reconciliation },
    value => { value.unknown = 0 },
    value => { value.financial_reconciliation.totals.gross_verified_receipts += 0.01 },
    value => { value.financial_reconciliation.totals.other_verified_receipts = 0.001 },
    value => { value.financial_reconciliation.partitions.push(clone(value.financial_reconciliation.partitions[0])) },
    value => { value.financial_reconciliation.partitions[0].operating_collections = 999 },
    value => { value.kpis.collected_revenue = 999 },
    value => { value.revenue_payments.by_payment_method.cash = 999 },
    value => { value.revenue_payments.by_order_type.registered = 999 },
  ]
  for (const mutate of mutations) {
    const branch = clone(fixture.day14), admin = clone(fixture.superDay)
    mutate(branch); mutate(admin)
    assert.equal(parseBranchAdminReport(branch), null)
    assert.throws(() => parseSuperAdminReport(admin))
  }
  assert.throws(() => parseReceiptReconciliation({}))
})
test('report partitions reject an out-of-scope branch or payment date', () => {
  const admin = clone(fixture.superDay)
  admin.financial_reconciliation.partitions[0].branch_id = '00000000-0000-4000-8000-000000229999'
  assert.throws(() => parseSuperAdminReport(admin))
  const branch = clone(fixture.day14)
  branch.financial_reconciliation.partitions[0].activity_date = '2026-10-13'
  assert.equal(parseBranchAdminReport(branch), null)
})
const id = '00000000-0000-4000-8000-000000229001'
const row = (closed = null, position = 1) => ({ id, order_reference: 'MR08-229', customer_display_name: 'Synthetic Customer', order_type: 'registered', service_code: 'book_binding', service_display_name: 'Book Binding', total_amount: 10, quantity: 1, total_pages: 1, paper_size: 'a4', created_at: '2026-10-14T00:00:00Z', status: 'confirmed', closed_at: closed, queue_lane: 'standard', queue_position: position })
const page = items => ({ cancellation_contract_version: 1, standard_queue_contract_version: 1, items, total_count: items.length, current_page: 1, page_size: 25, total_pages: items.length ? 1 : 0 })
const filters = status => ({ status, service: null, orderType: null, search: '', page: 1 })
test('cancelled history keeps original status and no queue position without the production page exception', async () => {
  const calls = []
  globalThis.__mr08Client = { rpc: async (name, args) => { calls.push([name,args]); return { error: null, data: page(args.p_status === 'pending' ? [] : [row('2026-10-14T00:00:00Z', null)]) } } }
  assert.equal(normalizeStatus('closed'), 'closed')
  const result = await getBranchOrders(filters('closed'))
  assert.equal(result.items[0].status, 'confirmed')
  assert.equal(result.items[0].queuePosition, null)
  assert.equal(calls.length, 2)
})
test('open Confirmed queue integrity remains strict and malformed or closed active membership is rejected', async () => {
  globalThis.__mr08Client = { rpc: async () => ({ error: null, data: page([row(null, null)]) }) }
  await assert.rejects(getBranchOrders(filters('confirmed')), /invalid effective Standard position/)
  globalThis.__mr08Client.rpc = async () => ({ error: null, data: page([row('2026-10-14T00:00:00Z', null)]) })
  await assert.rejects(getBranchOrders(filters('confirmed')), /Cancelled order returned/)
  const missing = row(); delete missing.closed_at
  globalThis.__mr08Client.rpc = async () => ({ error: null, data: page([missing]) })
  await assert.rejects(getBranchOrders(filters('confirmed')), /Missing cancellation history projection/)
  globalThis.__mr08Client.rpc = async () => ({ error: null, data: page([row()]) })
  assert.equal((await getBranchOrders(filters('confirmed'))).items[0].queuePosition, 1)
})
test('legacy database never receives a closed token; unsafe legacy active membership is explicitly unavailable', async () => {
  const calls = []
  globalThis.__mr08Client = { rpc: async (name, args) => { calls.push(args.p_status); const data = page([]); delete data.cancellation_contract_version; return { error: null, data } } }
  await assert.rejects(getBranchOrders(filters('closed')), CancellationContractUnavailableError)
  assert.deepEqual(calls, ['pending'])
  globalThis.__mr08Client.rpc = async () => { const data = page([row('2026-10-14T00:00:00Z', null)]); delete data.cancellation_contract_version; return { error: null, data } }
  await assert.rejects(getBranchOrders(filters('confirmed')), CancellationContractUnavailableError)
})
test('CSV financial datasets preserve operating values and reconcile cancelled/other/gross with explicit unallocated rows', () => {
  const report = parseSuperAdminReport(fixture.superDay)
  for (const dataset of ['daily-sales','service-performance','branch-performance','customer-activity']) {
    const data = dataFor(dataset, report)
    const amountColumn = data.headers.indexOf('Gross Verified Receipts (PHP)')
    assert.equal(data.rows.reduce((sum, row) => sum + Number(row[amountColumn]), 0), 32)
    assert.ok(data.headers.includes('Operating Collections (PHP)'))
  }
  const receipts = dataFor('receipt-reconciliation', report)
  assert.ok(receipts.rows.some(row => row[4] === 'Unallocated' && row[5] === 'Unallocated' && row[17] === 12))
})
test('HTTP CSV retains escaping, formula-injection protection and no-store headers', async () => {
  const report = clone(fixture.superDay)
  report.branches[0].name = '=SUM(1,2) "Synthetic"'
  globalThis.__mr08Client = { rpc: async () => ({ error: null, data: report }) }
  const response = await GET(new Request('https://swiftpress.invalid/super-admin/reports/export?dataset=receipt-reconciliation&branch=' + report.report.selected_branch_id + '&from=2026-10-14&to=2026-10-14'))
  assert.equal(response.status, 200)
  assert.equal(response.headers.get('Cache-Control'), 'private, no-store')
  const csv = await response.text()
  assert.match(csv, /"'=SUM\(1,2\) ""Synthetic"""/)
  assert.match(csv, /Cancelled-Order Receipts/)
})
