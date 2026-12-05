import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { dirname, join } from 'node:path'
import test from 'node:test'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const serverReact = require(join(dirname(require.resolve('react')), 'react.react-server.js'))

function load(path, dependencies, diagnostics) {
  const testModule = { exports: {} }
  const code = ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText
  new Function('module', 'exports', 'require', 'console', code)(testModule, testModule.exports,
    name => name in dependencies ? dependencies[name] : require(name), { error: value => diagnostics.push(value) })
  return testModule.exports
}

// Supply a renderer-like request dispatcher to the actual installed React.cache.
// This proves request cache routing without claiming an authenticated browser render.
async function request(run) {
  const internals = serverReact.__SERVER_INTERNALS_DO_NOT_USE_OR_WARN_USERS_THEY_CANNOT_UPGRADE
  const previous = internals.A
  const values = new Map()
  internals.A = { getCacheForType(factory) {
    if (!values.has(factory)) values.set(factory, factory())
    return values.get(factory)
  } }
  try { return await run() } finally { internals.A = previous }
}

const id = '00000000-0000-4000-8000-000000204001'
const queueItem = { order_id: id, service_code: 'bw_print', order_type: 'registered',
  effective_position: 1, can_start_now: true, start_block_reason: null }
const schedule = { capacity: 3, in_use: 1, available_slots: 2, items: [queueItem] }
const workspaceRow = { id, order_reference: 'TEST-204', customer_name: 'Synthetic Customer', order_type: 'registered',
  service_code: 'bw_print', status: 'confirmed', quantity: 2, total_pages: 3, printable_pages: 2, blank_pages: 1,
  paper_size: 'a4', paper_stock_display_name: 'Locked Paper', position: 1, earliest_ready_at: null,
  created_at: '2026-10-06T00:00:00Z', finishing_items: [], standard_queue: queueItem }
const workspace = { contract_version: 1, schedule, orders: [workspaceRow] }
const summary = { id, order_reference: 'TEST-204', customer_display_name: 'Synthetic Customer', order_type: 'registered',
  service_code: 'bw_print', service_display_name: 'B&W Print', total_amount: 10, quantity: 2, total_pages: 3,
  paper_size: 'a4', created_at: '2026-10-06T00:00:00Z', status: 'confirmed', queue_lane: 'standard', queue_position: 7 }
const dashboard = { counts: { active: 1, pending: 0, confirmed: 1, processing: 0, ready_for_claiming: 0 },
  recent_active_orders: [summary], standard_queue_contract_version: 1, standard_queue: schedule }
const ordersPage = { cancellation_contract_version: 1, items: [{ ...summary, queue_position: 1, closed_at: null }], total_count: 1, current_page: 1, page_size: 25,
  total_pages: 1, standard_queue_contract_version: 1 }
const detail = { ...summary, branch_name: 'Synthetic Branch', printable_pages: 2, blank_pages: 1,
  paper_stock_display_name: 'Locked Paper', confirmed_at: null, processing_started_at: null, ready_at: null,
  completed_at: null, files: [], history: [], cost_items: [], page_analyses: [], finishing_items: [],
  estimate: null, payment: null, standard_queue_contract_version: 1, standard_queue: queueItem }
const filters = { status: 'confirmed', service: null, orderType: null, search: '', page: 1 }

function harness(responses = {}) {
  const calls = [], diagnostics = []
  const defaults = { get_branch_standard_operations_workspace: workspace,
    get_branch_standard_queue_schedule: schedule, get_branch_admin_dashboard: dashboard,
    get_branch_admin_orders: ordersPage, get_branch_admin_order_detail: detail,
    get_branch_bw_print_queue: [{ ...workspaceRow }], get_branch_colored_print_queue: [],
    get_branch_book_binding_queue: [], get_branch_photo_print_queue: [] }
  const auth = { requireBranchAdmin: async () => ({ supabase: { rpc: async name => {
    calls.push(name)
    const response = name in responses ? responses[name] : { data: defaults[name], error: null }
    if (response instanceof Error) throw response
    return response
  } } }) }
  const branch = load('./branch-admin-workspace.ts', { 'server-only': {}, react: serverReact, '../auth/branch-admin': auth }, diagnostics)
  const standard = load('./standard-operations.ts', { 'server-only': {}, react: serverReact, '../auth/branch-admin': auth,
    './branch-admin-workspace': branch }, diagnostics)
  return { calls, diagnostics, branch, standard }
}

test('v1 operations and capacity share one actual React.cache read per request', async () => {
  const h = harness()
  await request(async () => {
    const [orders, capacity] = await Promise.all([h.standard.getStandardOperations(), h.standard.getStandardCapacity()])
    assert.equal(orders[0].position, 1)
    assert.equal(orders[0].printablePages, 2)
    assert.deepEqual(capacity, { capacity: 3, inUse: 1 })
    assert.deepEqual(h.calls, ['get_branch_standard_operations_workspace'])
    assert.equal(h.standard.buildSuggestedBatches(orders)[0].workload, 4)
  })
  await request(() => h.standard.getStandardCapacity())
  assert.deepEqual(h.calls, ['get_branch_standard_operations_workspace', 'get_branch_standard_operations_workspace'])
  assert.deepEqual(h.diagnostics, [])
})

for (const code of ['PGRST202', '42883']) {
  test(`${code} alone selects exact legacy fanout`, async () => {
    const h = harness({ get_branch_standard_operations_workspace: { error: { code } } })
    await request(async () => {
      assert.equal((await h.standard.getStandardOperations()).length, 1)
      await h.standard.getStandardCapacity()
    })
    assert.deepEqual(h.calls, ['get_branch_standard_operations_workspace', 'get_branch_standard_queue_schedule',
      'get_branch_bw_print_queue', 'get_branch_colored_print_queue', 'get_branch_book_binding_queue',
      'get_branch_photo_print_queue', 'get_branch_admin_order_detail'])
  })
}

for (const code of ['57014', '42501', '55000', 'PT409']) {
  test(`${code} fails closed with no fallback or retry`, async () => {
    const h = harness({ get_branch_standard_operations_workspace: { error: { code, message: 'Synthetic error' } } })
    await request(() => assert.rejects(h.standard.getStandardOperations()))
    assert.deepEqual(h.calls, ['get_branch_standard_operations_workspace'])
    assert.deepEqual(Object.keys(h.diagnostics[0]).sort(),
      ['operation', 'context', 'errorCode', 'errorMessage', 'errorDetails', 'errorHint'].sort())
  })
}
test('network error fails closed', async () => {
  const h = harness({ get_branch_standard_operations_workspace: new Error('Synthetic network failure') })
  await request(() => assert.rejects(h.standard.getStandardOperations()))
  assert.deepEqual(h.calls, ['get_branch_standard_operations_workspace'])
})

const malformed = [null, { ...workspace, contract_version: 2 }, { ...workspace, contract_version: '1' },
  { ...workspace, orders: null }, { ...workspace, orders: [] }, { ...workspace, orders: [workspaceRow, workspaceRow] },
  { ...workspace, orders: [{ ...workspaceRow, finishing_items: [null] }] },
  { ...workspace, orders: [{ ...workspaceRow, files: [] }] },
  { ...workspace, orders: [{ ...workspaceRow, position: 7 }] },
  { ...workspace, orders: [{ ...workspaceRow, standard_queue: null }] },
  { ...workspace, orders: [{ ...workspaceRow, status: 'processing' }] },
  { ...workspace, schedule: { ...schedule, available_slots: 3 } },
  { ...workspace, schedule: { ...schedule, items: [{ ...queueItem, effective_position: 2 }] } },
  { ...workspace, schedule: { ...schedule, items: [queueItem, queueItem] } },
  { ...workspace, schedule: { ...schedule, items: [{ ...queueItem, can_start_now: false }] } }]
for (const [index, data] of malformed.entries()) {
  test(`malformed present workspace ${index + 1} fails closed`, async () => {
    const h = harness({ get_branch_standard_operations_workspace: { data, error: null } })
    await request(() => assert.rejects(h.standard.getStandardOperations()))
    assert.deepEqual(h.calls, ['get_branch_standard_operations_workspace'])
  })
}

for (const [name, method, args] of [
  ['get_branch_admin_dashboard', 'getBranchDashboard', []],
  ['get_branch_admin_orders', 'getBranchOrders', [filters]],
  ['get_branch_admin_order_detail', 'getBranchOrderDetail', [id]],
]) {
  test(`${method} v1 performs one business RPC`, async () => {
    const h = harness()
    await request(() => h.branch[method](...args))
    assert.deepEqual(h.calls, [name])
  })
  test(`${method} absent version retains legacy schedule`, async () => {
    const data = structuredClone({ get_branch_admin_dashboard: dashboard, get_branch_admin_orders: ordersPage,
      get_branch_admin_order_detail: detail }[name])
    delete data.standard_queue_contract_version
    delete data.standard_queue
    const h = harness({ [name]: { data, error: null } })
    await request(() => h.branch[method](...args))
    assert.deepEqual(h.calls, [name, 'get_branch_standard_queue_schedule'])
  })
  for (const version of [null, '1', 2, undefined]) {
    test(`${method} present malformed version ${String(version)} rejects`, async () => {
      const data = { ...({ get_branch_admin_dashboard: dashboard, get_branch_admin_orders: ordersPage,
        get_branch_admin_order_detail: detail }[name]), standard_queue_contract_version: version }
      const h = harness({ [name]: { data, error: null } })
      await request(() => assert.rejects(h.branch[method](...args)))
      assert.deepEqual(h.calls, [name])
    })
  }
}

test('Dashboard embedded membership remains fail-closed', async () => {
  const h = harness({ get_branch_admin_dashboard: { data: { ...dashboard, standard_queue: { ...schedule, items: [] } } } })
  await request(() => assert.rejects(h.branch.getBranchDashboard()))
  assert.deepEqual(h.calls, ['get_branch_admin_dashboard'])
})
test('Orders v1 missing effective position fails closed', async () => {
  const h = harness({ get_branch_admin_orders: { data: { ...ordersPage, items: [{ ...summary, queue_position: null }] } } })
  await request(() => assert.rejects(h.branch.getBranchOrders(filters)))
  assert.deepEqual(h.calls, ['get_branch_admin_orders'])
})
for (const item of [null, { ...queueItem, order_id: '00000000-0000-4000-8000-000000204002' },
  { ...queueItem, service_code: 'photo_print' }, { ...queueItem, order_type: 'walk_in' }]) {
  test(`Detail rejects inconsistent embedded item ${JSON.stringify(item)}`, async () => {
    const h = harness({ get_branch_admin_order_detail: { data: { ...detail, standard_queue: item } } })
    await request(() => assert.rejects(h.branch.getBranchOrderDetail(id)))
    assert.deepEqual(h.calls, ['get_branch_admin_order_detail'])
  })
}
test('Processing detail v1 needs no schedule', async () => {
  const h = harness({ get_branch_admin_order_detail: { data: { ...detail, status: 'processing', queue_position: null, standard_queue: null } } })
  const result = await request(() => h.branch.getBranchOrderDetail(id))
  assert.equal(result.standardQueue, null)
  assert.deepEqual(h.calls, ['get_branch_admin_order_detail'])
})
