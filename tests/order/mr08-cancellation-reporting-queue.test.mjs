import { withRpcFailureImport } from '../helpers/rpc-failure-module.mjs'
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import ts from 'typescript'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
import { renderToStaticMarkup } from 'react-dom/server'
import React from 'react'
import { parseCancelledOrdersReport, readCancelledOrdersReport } from '../../lib/reporting/cancelled-orders.ts'
import { parseReceiptReconciliation, collectionLabel, reportFinancialValue } from '../../lib/payments/reporting-classification.ts'

const fixture = JSON.parse(readFileSync(new URL('./fixtures/mr08-report-v2.json', import.meta.url), 'utf8'))
const url = code => 'data:text/javascript;base64,' + Buffer.from(code).toString('base64')
const auth = url('export async function requireBranchAdmin(){return {supabase:globalThis.__mr08Client}} export async function requireSuperAdmin(){return {supabase:globalThis.__mr08Client}}')
const historyReader = new URL('../../lib/reporting/cancelled-orders.ts', import.meta.url).href
const classification = new URL('../../lib/payments/reporting-classification.ts', import.meta.url).href
const require = createRequire(import.meta.url)
const reactRuntime = pathToFileURL(require.resolve('react/jsx-runtime')).href
const reactUrl = pathToFileURL(require.resolve('react')).href
const compile = (path, replacements = {}, extra = '') => {
  let source = readFileSync(new URL(path, import.meta.url), 'utf8').replace("import 'server-only'", '')
  for (const [key, value] of Object.entries(replacements)) source = source.replaceAll("'" + key + "'", JSON.stringify(value))
  source = source.replaceAll("'./selective-export-control'", JSON.stringify(url('export function SelectiveExportControl(){return null}')))
  source = source.replaceAll("'@/lib/public/shop-branding'", JSON.stringify(url('export async function getPublicShopBranding(){return {shop_name:"SwiftPress"}}')))
  source = source.replace(/(['"])(\.[^'"]*\/(?:category-analysis|selective-report-sections|stat-card-styles))\1/g, (_match, _quote, specifier) => JSON.stringify(new URL(specifier + '.ts', new URL(path, import.meta.url)).href))
  return url(ts.transpileModule(withRpcFailureImport(source + extra), { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } }).outputText.replaceAll('\"react/jsx-runtime\"', JSON.stringify(reactRuntime)))
}
const branchUrl = compile('../../lib/staff/branch-admin-reports.ts', { '../auth/branch-admin': auth, '../payments/reporting-classification': classification, '../reporting/cancelled-orders': historyReader })
const { parseBranchAdminReport, normalizeReportPeriod: normalizeBranchPeriod } = await import(branchUrl)
const superUrl = compile('../../lib/super-admin/reporting-and-export.ts', { '../auth/super-admin': auth, '../payments/reporting-classification': classification, '../reporting/cancelled-orders': historyReader })
const { parseSuperAdminReport, normalizeReportPeriod: normalizeSuperPeriod } = await import(superUrl)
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
  assert.equal(collectionLabel(branch.financialReconciliation), 'Collected Revenue')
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
test('exact legacy shapes remain readable while presentation suppresses financial values', () => {
  for (const [value, parse] of [[fixture.day14, parseBranchAdminReport], [fixture.superDay, parseSuperAdminReport]]) {
    const legacy = clone(value)
    delete legacy.reporting_contract_version; delete legacy.financial_reconciliation
    const report = parse(legacy)
    assert.equal(report.financialReconciliation, null)
    assert.equal(collectionLabel(report.financialReconciliation), 'Collected Revenue')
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
test('normal financial CSV fields reconcile and expose no reconciliation categories', () => {
  const report = parseSuperAdminReport(fixture.superDay)
  for (const dataset of ['daily-sales','service-performance','branch-performance','customer-activity']) {
    const data = dataFor(dataset, report)
    const amountColumn = data.headers.indexOf('Collected Revenue (PHP)')
    assert.ok(amountColumn >= 0)
    if (dataset !== 'customer-activity') assert.equal(data.rows.reduce((sum, row) => sum + Number(row[amountColumn]), 0), 10)
    assert.ok(data.headers.includes('Successful Payments'))
    assert.ok(data.headers.every(label => !/Gross|Cancelled|Other Verified|Classification|Integrity/.test(label)))
  }
  const legacy = { ...report, financialReconciliation: null }
  const data = dataFor('branch-performance', legacy)
  for (const name of ['Collected Revenue (PHP)','Successful Payments','Average Order Value (PHP)']) {
    assert.ok(data.rows.every(row => row[data.headers.indexOf(name)] === 'Temporarily unavailable'))
  }
  assert.equal(reportFinancialValue(null, 11900), 'Temporarily unavailable')
})
test('HTTP CSV retains escaping, formula-injection protection and no-store headers', async () => {
  const report = clone(fixture.superDay)
  report.branch_performance[0].branch_name = '=SUM(1,2) "Synthetic"'
  globalThis.__mr08Client = { rpc: async name => name === 'get_admin_cancelled_orders_report' ? ({ error: { code: 'PGRST202' }, data: null }) : ({ error: null, data: report }) }
  const response = await GET(new Request('https://swiftpress.invalid/super-admin/reports/export?dataset=branch-performance&branch=' + report.report.selected_branch_id + '&from=2026-10-14&to=2026-10-14'))
  assert.equal(response.status, 200)
  assert.equal(response.headers.get('Cache-Control'), 'private, no-store')
  const csv = await response.text()
  assert.match(csv, /"'=SUM\(1,2\) ""Synthetic"""/)
  assert.match(csv, /Collected Revenue/); assert.doesNotMatch(csv, /Cancelled-Order Receipts|Gross Verified/)
})

test('removed reconciliation dataset is rejected with no-store', async () => {
  const response = await GET(new Request('https://swiftpress.invalid/super-admin/reports/export?dataset=receipt-reconciliation&from=2026-10-14&to=2026-10-14'))
  assert.equal(response.status, 400)
  assert.equal(response.headers.get('Cache-Control'), 'private, no-store')
})

const sharedStub = url('export function PaginationControls(){return null} export function ReportControls(){return null} export function StatusBadge({children}){return children} export function PrintReportControl(){return null} export function CustomRangePanel(){return null} export function ReportPrintControl(){return null} export async function getPublicShopBranding(){return {shop_name:"Synthetic Shop"}} export default function Empty(){return null}')
const dailyTables = compile('../../components/super-admin/reporting-data-tables.tsx', { react: reactUrl, './pagination-controls': sharedStub, './status-badge': sharedStub })
const navigation = compile('../../components/super-admin/report-section-navigation.tsx', { react: reactUrl })
const cancelledComponent = compile('../../components/order/cancelled-orders.tsx')
const { CancelledOrders } = await import(cancelledComponent)
const { ReportingAndExport } = await import(compile('../../components/super-admin/reporting-and-export.tsx', {
  '../../lib/payments/reporting-classification': classification, '../../components/order/cancelled-orders': cancelledComponent,
  './report-controls': sharedStub, './reporting-data-tables': dailyTables, './report-section-navigation': navigation,
  './stat-card-styles': new URL('../../components/super-admin/stat-card-styles.ts', import.meta.url).href, './status-badge': sharedStub,
}))
const { FormalReport } = await import(compile('../../app/super-admin/reports/print/page.tsx', {
  '../../../../lib/payments/reporting-classification': classification, '../../../../components/order/cancelled-orders': cancelledComponent,
  '@/lib/public/shop-branding': sharedStub, '../../../../components/super-admin/report-print-control': sharedStub,
  '../../../../lib/auth/super-admin': auth, '../../../../lib/super-admin/reporting-and-export': superUrl,
}, '\nexport { FormalReport };'))
const reportStub = url(`export * from ${JSON.stringify(branchUrl)}; export async function getBranchAdminReport(){return globalThis.__renderReport}`)
const workspaceStub = url('export async function getBranchAdminContext(){return {displayName:"Synthetic Admin"}}')
const linkStub = url('export default function Link({children}){return children}')
const { BranchReportView } = await import(compile('../../app/staff/reports/page.tsx', {
  '../../../lib/payments/reporting-classification': classification, '../../../components/order/cancelled-orders': cancelledComponent,
  '@/components/layout/protected-screen': url('export function ProtectedScreen({children}){return children}'),
  '@/components/layout/screen-preview': url('export function RememberSummary(){return null}'),
  '@/lib/public/shop-branding': sharedStub, '@/web/link': linkStub, '@/web/form': linkStub,
  '../../../lib/staff/branch-admin-workspace': workspaceStub, '../../../lib/staff/branch-admin-reports': reportStub,
  './inventory-status-table': sharedStub, './print-report-control': sharedStub, './custom-range-panel': sharedStub,
}))
const branchId = fixture.superDay.report.selected_branch_id
const historyRow = (at = '2026-10-14T00:00:00+00:00') => ({ order_id: id, order_reference: 'HISTORY-SYNTHETIC', customer_display_name: 'Synthetic Customer', closed_at: at, closure_reason: 'Synthetic cancellation reason', branch_id: branchId, branch_name: 'Synthetic Branch' })
const history = (items = [historyRow()], total = items.length) => ({ cancellation_history_version: 1, branch_id: branchId, start_date: '2026-10-14', end_date: '2026-10-14', total_count: total, items })
const html = element => renderToStaticMarkup(element)

test('history reader accepts Manila midnight and rejects adjacent dates, bad scope and incomplete counts', () => {
  for (const at of ['2026-10-13T16:00:00+00:00','2026-10-14T15:59:59+00:00']) assert.equal(parseCancelledOrdersReport(history([historyRow(at)]), branchId, '2026-10-14', '2026-10-14').total_count, 1)
  for (const at of ['2026-10-13T15:59:59+00:00','2026-10-14T16:00:00+00:00']) assert.throws(() => parseCancelledOrdersReport(history([historyRow(at)]), branchId, '2026-10-14', '2026-10-14'))
  assert.throws(() => parseCancelledOrdersReport(history(), id, '2026-10-14', '2026-10-14'))
  assert.throws(() => parseCancelledOrdersReport(history([], 1), branchId, '2026-10-14', '2026-10-14'))
  const all = {...history(),branch_id:null}
  assert.equal(parseCancelledOrdersReport(all,null,'2026-10-14','2026-10-14').items[0].branch_name,'Synthetic Branch')
})
test('only missing RPC codes produce the narrow absent-history compatibility state', async () => {
  for (const code of ['PGRST202','42883']) assert.equal(await readCancelledOrdersReport({rpc:async()=>({error:{code},data:null})},branchId,'2026-10-14','2026-10-14'),null)
  await assert.rejects(readCancelledOrdersReport({rpc:async()=>({error:{code:'42501'},data:null})},branchId,'2026-10-14','2026-10-14'))
  await assert.rejects(readCancelledOrdersReport({rpc:async()=>({error:null,data:{}})},branchId,'2026-10-14','2026-10-14'))
})
test('history renders no markup for zero or missing history; positive rows are informational only', () => {
  for (const printMode of [false,true]) {
    assert.equal(html(React.createElement(CancelledOrders,{history:history([]),printMode})), '')
    assert.equal(html(React.createElement(CancelledOrders,{history:null,printMode})), '')
    const positive = html(React.createElement(CancelledOrders,{history:history(),printMode,showBranch:true}))
    assert.match(positive,/Cancelled Orders/); assert.match(positive,/Synthetic cancellation reason/); assert.match(positive,/Synthetic Branch/)
    assert.doesNotMatch(positive,/<button|Receipt|Revenue|Refund|Reopen/)
  }
})
test('bounded history discloses true count rather than implying all rows are displayed', () => {
  const bounded = history(Array.from({length:10},(_,n)=>({...historyRow(),order_id:`00000000-0000-4000-8000-${String(n+1).padStart(12,'0')}`})),27)
  parseCancelledOrdersReport(bounded,branchId,'2026-10-14','2026-10-14')
  assert.match(html(React.createElement(CancelledOrders,{history:bounded})),/27 cancelled orders.*Showing the 10 most recent/)
})
for (const printMode of [false,true]) {
 test(`actual Branch report rendering hides legacy finances and conditionally includes history (print=${printMode})`, async () => {
  const report = parseBranchAdminReport(fixture.day14)
  report.financialReconciliation=null; report.kpis.collectedRevenue=11900; report.kpis.successfulPaymentCount=987654
  report.cancelledOrders=history([]); globalThis.__renderReport=report
  const legacy = html(await BranchReportView({searchParams:Promise.resolve({period:'custom',from:'2026-10-14',to:'2026-10-14'}),printMode}))
  assert.match(legacy,/Collected Revenue/); assert.match(legacy,/Temporarily unavailable/)
  assert.doesNotMatch(legacy,/11,900|987654|Legacy Gross|Operating Collections|Verified Receipt|Cancelled Orders/)
  const corrected=parseBranchAdminReport(fixture.day14);corrected.cancelledOrders=history();globalThis.__renderReport=corrected
  const active=html(await BranchReportView({searchParams:Promise.resolve({period:'custom',from:'2026-10-14',to:'2026-10-14'}),printMode}))
  assert.match(active,/Successful payments/i);assert.match(active,/Cancelled Orders/);assert.match(active,/Synthetic cancellation reason/)
  assert.doesNotMatch(active,/Verified Receipt Reconciliation|Gross Verified/)
 })
 test(`actual Super Admin report rendering hides legacy finances and conditionally includes history (print=${printMode})`, () => {
  const report=parseSuperAdminReport(fixture.superDay);report.financialReconciliation=null
  report.kpis.collected_revenue=11900;report.kpis.successful_payment_count=987654;report.cancelledOrders=history([])
  const render = report => printMode ? React.createElement(FormalReport,{shopName:'Synthetic Shop',report,period:{mode:'custom',startDate:'2026-10-14',endDate:'2026-10-14'},selection:{mode:'full'},backHref:'/super-admin/reports'}) : React.createElement(ReportingAndExport,{shopName:'Synthetic Shop',report,period:{mode:'day',startDate:'2026-10-14',endDate:'2026-10-14'},printMode:true})
  const legacy=html(render(report));assert.match(legacy,/Collected Revenue/);assert.match(legacy,/Temporarily unavailable/)
  assert.doesNotMatch(legacy,/11,900|987654|Legacy Gross|Operating Collections|Verified Receipt|Cancelled Orders/)
  const corrected=parseSuperAdminReport(fixture.superDay);corrected.cancelledOrders=history()
  assert.match(html(render(corrected)),/Cancelled Orders/)
 })
}

test('both existing period resolvers agree for Today, Week, Month and custom at the Manila day boundary', t => {
  t.mock.timers.enable({apis:['Date'], now:Date.parse('2026-10-14T15:59:59Z')})
  for (const [period,start,end] of [['day','2026-10-14','2026-10-14'],['week','2026-10-12','2026-10-14'],['month','2026-10-01','2026-10-14'],['custom','2026-09-30','2026-10-13']]) {
    for (const normalize of [normalizeBranchPeriod,normalizeSuperPeriod]) {
      const resolved=normalize({period,from:'2026-09-30',to:'2026-10-13'})
      assert.equal(resolved.startDate,start);assert.equal(resolved.endDate,end)
      const scoped={...history([historyRow(`${start}T00:00:00+08:00`)]),start_date:start,end_date:end}
      assert.equal(parseCancelledOrdersReport(scoped,branchId,start,end).total_count,1)
    }
  }
  t.mock.timers.tick(1000)
  for (const normalize of [normalizeBranchPeriod,normalizeSuperPeriod]) assert.equal(normalize({period:'day'}).startDate,'2026-10-15')
})
test('cancellation ordering retains database microsecond precision before UUID tie-breaking', () => {
  const rows=[{...historyRow('2026-10-14T00:00:00.000002Z'),order_id:'00000000-0000-4000-8000-000000999999'},historyRow('2026-10-14T00:00:00.000001Z')]
  assert.equal(parseCancelledOrdersReport(history(rows),branchId,'2026-10-14','2026-10-14').total_count,2)
  assert.throws(()=>parseCancelledOrdersReport(history(rows.reverse()),branchId,'2026-10-14','2026-10-14'))
})

const operationalWorkspace = compile('../../lib/staff/branch-admin-workspace.ts', { '../auth/branch-admin': auth, react: url('export function cache(fn){return fn}') })
const ordersWorkspace = url(`import * as actual from ${JSON.stringify(operationalWorkspace)};
export const {normalizeOrderType,normalizePage,normalizeSearch,normalizeService,normalizeStatus,serviceLabels,staffStatuses,CancellationContractUnavailableError}=actual;
export async function getBranchOrders(filters){globalThis.__ordersFilters=filters;return actual.getBranchOrders(filters)}
export async function getBranchDashboard(){return {counts:{active:1,readyForClaiming:0}}}`)
const orderTable = url('export function BranchOrderTable({orders}){return orders.map(row=>row.orderReference).join(", ")}')
const { default: OrdersScreen } = await import(compile('../../app/staff/orders/page.tsx', { '@/web/link':linkStub, '@/web/form':linkStub,
  '@/components/layout/protected-screen': url('export function ProtectedScreen({children}){return children}'),
  '@/components/layout/screen-preview': url('export function RememberSummary(){return null}'),
  '../../../components/staff/branch-order-table':orderTable, '../../../lib/staff/branch-admin-workspace':ordersWorkspace }))
async function OrdersPage(props) {
  const screen = OrdersScreen(props)
  assert.equal(screen.props.role, 'branch_admin')
  const content = screen.props.children
  return content.type(content.props)
}
test('actual Orders page shows exactly the five operational tabs and normal Confirmed content on the corrected contract', async()=>{
  globalThis.__mr08Client={rpc:async()=>({error:null,data:page([row()])})}
  const result=html(await OrdersPage({searchParams:Promise.resolve({status:'closed'})}))
  assert.equal(globalThis.__ordersFilters.status,'confirmed')
  for(const status of ['Pending','Confirmed','Processing','Ready for Claiming','Completed']) assert.match(result,new RegExp(status))
  assert.match(result,/MR08-229/);assert.doesNotMatch(result,/Cancelled|temporarily unavailable/)
})
test('legacy unsafe Confirmed page remains narrowly unavailable and unexpected errors are propagated', async()=>{
  globalThis.__mr08Client={rpc:async()=>{const data=page([row('2026-10-14T00:00:00Z',null)]);delete data.cancellation_contract_version;return {error:null,data}}}
  assert.match(html(await OrdersPage({searchParams:Promise.resolve({status:'confirmed'})})),/temporarily unavailable/)
  globalThis.__mr08Client.rpc=async()=>({error:{code:'XX000'},data:null})
  await assert.rejects(OrdersPage({searchParams:Promise.resolve({status:'confirmed'})}))
})

test('legacy open and empty pages cannot certify cancellation-free totals for any operational status', async()=>{
  for(const status of ['pending','confirmed','processing','ready_for_claiming','completed']) {
    for(const items of [[],[{...row(),status}]]) {
      globalThis.__mr08Client={rpc:async()=>{const data=page(items);delete data.cancellation_contract_version;return {error:null,data}}}
      await assert.rejects(getBranchOrders(filters(status)),CancellationContractUnavailableError)
    }
  }
})
