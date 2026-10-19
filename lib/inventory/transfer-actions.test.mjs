import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { randomUUID } from 'node:crypto'
import test from 'node:test'
import ts from 'typescript'

const source = readFileSync(new URL('./transfer-actions.ts', import.meta.url), 'utf8')
const workspaceSource = readFileSync(new URL('../../components/inventory-transfer-workspace.tsx', import.meta.url), 'utf8')
const testModule = { exports: {} }
const code = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText
let revalidations = []
new Function('module', 'exports', 'require', code)(testModule, testModule.exports, name => {
  if (name === 'server-only') return {}
  if (name === 'node:crypto') return { randomUUID }
  if (name === 'next/cache') return { revalidatePath: path => revalidations.push(path) }
  throw new Error(`Unexpected dependency ${name}`)
})
const { submitTransfer } = testModule.exports
const id = '00000000-0000-4000-8000-000000207102'
const branch = '00000000-0000-4000-8000-000000207001'
const item = '00000000-0000-4000-8000-000000207021'
const key = '00000000-0000-4000-8000-000000207106'
const initial = { status: 'idle', message: '', key }

function form(entries) {
  const data = new FormData()
  for (const [name, value] of Object.entries({ operation_id: key, transfer_id: id, ...entries }))
    data.set(name, value)
  return data
}
test('decision UI fixes approval to the full requested quantity', () => {
  assert.match(workspaceSource, /Approve full requested quantity/)
  assert.doesNotMatch(workspaceSource, /Approve full or partial quantity/)
  assert.match(workspaceSource, /type="hidden" name="quantity" value=\{transfer\.selected_quantity\}/)
  assert.doesNotMatch(workspaceSource, /Whole approved quantity/)
})
test('Branch Admin submits only dedicated request RPC with validated selected unit and quantity', async () => {
  const calls = []
  revalidations = []
  const result = await submitTransfer('branch', initial, form({
    operation: 'request', source_branch_id: branch, inventory_item_id: item, unit: 'ream', quantity: '2',
  }), async (name, args) => { calls.push({ name, args }); return { data: { id: key }, error: null } })
  assert.equal(result.status, 'success')
  assert.equal(calls.length, 1)
  assert.equal(calls[0].name, 'request_interbranch_stock')
  assert.equal(calls[0].args.p_request_id, key)
  assert.equal(calls[0].args.p_quantity, '2')
  assert.ok(revalidations.includes('/staff/inventory/transfers'))
})
test('full approval submits the requested quantity through the existing decision RPC', async () => {
  const calls = []
  const result = await submitTransfer('branch', initial,
    form({ operation: 'decide', decision: 'approve', quantity: '10' }),
    async (name, args) => { calls.push({ name, args }); return { data: {
      id, status: 'settled', contract_version: 'atomic-v1', requested_action: 'approve',
      approved_base: 10, selected_quantity: 10,
    }, error: null } })
  assert.equal(result.status, 'success')
  assert.equal(calls.length, 1)
  assert.equal(calls[0].name, 'decide_interbranch_stock')
  assert.deepEqual(calls[0].args, { p_transfer_id: id, p_action: 'approve',
    p_selected_quantity: '10', p_operation_id: key, p_reason: null })
  assert.equal((await submitTransfer('branch', initial,
    form({ operation: 'decide', decision: 'reject' }),
    async (name, args) => ({ data: { id, status: args.p_action === 'reject' ? 'rejected' : 'settled',
      contract_version: 'atomic-v1', requested_action: 'reject' }, error: null }))).status, 'success')
})
test('insufficient stock rejection is a confirmed result', async () => {
  revalidations = []
  const result = await submitTransfer('branch', initial,
    form({ operation: 'decide', decision: 'approve', quantity: '10' }),
    async () => ({ data: {
      id, status: 'rejected', contract_version: 'atomic-v1', requested_action: 'approve',
      rejection_code: 'INSUFFICIENT_STOCK', approved_base: 0, selected_quantity: 10,
    }, error: null }))
  assert.equal(result.status, 'success')
  assert.match(result.message, /insufficient stock/i)
  assert.match(result.message, /no stock was transferred/i)
  assert.deepEqual(revalidations, ['/staff/inventory/transfers', '/super-admin/inventory/transfers',
    '/staff/inventory', '/super-admin/inventory'])
})
test('unexpected rejection result fails closed', async () => {
  const result = await submitTransfer('branch', initial,
    form({ operation: 'decide', decision: 'approve', quantity: '10' }),
    async () => ({ data: { id, status: 'rejected', contract_version: 'atomic-v1',
      requested_action: 'approve' }, error: null }))
  assert.equal(result.status, 'error')
})
test('invalid quantity and mismatched operation key fail before RPC dispatch', async () => {
  for (const data of [
    form({ operation: 'request', source_branch_id: branch, inventory_item_id: item, unit: 'ream', quantity: '1.5' }),
    form({ operation: 'decide', decision: 'approve', quantity: '1.5' }),
    form({ operation: 'decide', decision: 'reject', operation_id: randomUUID() }),
  ]) {
    let called = false
    const result = await submitTransfer('branch', initial, data,
      async () => { called = true; return { data: { id }, error: null } })
    assert.equal(result.status, 'error')
    assert.equal(called, false)
  }
})
test('Super Admin has visibility only and obsolete transfer actions are unavailable', async () => {
  for (const [role, operation] of [
    ['super', 'decide'], ['super', 'cancel'], ['super', 'settle'],
    ['branch', 'dispatch'], ['branch', 'receive'],
  ]) {
    let called = false
    const result = await submitTransfer(role, initial, form({ operation, decision: 'approve', quantity: '2' }),
      async () => { called = true; return { data: { id }, error: null } })
    assert.equal(result.status, 'error')
    assert.equal(called, false)
  }
})
test('legacy decision response fails closed even when an RPC returns a request ID', async () => {
  const result = await submitTransfer('branch', initial,
    form({ operation: 'decide', decision: 'approve', quantity: '2' }),
    async () => ({ data: { id, status: 'approved', approved_base: 2 }, error: null }))
  assert.equal(result.status, 'error')
  assert.match(result.message, /atomic transfer contract is unavailable/i)
  assert.equal(result.key, key)
})
test('rejected RPC promise returns an uncertain outcome with the operation identifier intact', async () => {
  revalidations = []
  let calls = 0
  const result = await submitTransfer('branch', initial, form({ operation: 'decide', decision: 'approve', quantity: '2' }),
    async () => { calls += 1; throw new Error('transport lost') })
  assert.equal(calls, 1)
  assert.equal(result.status, 'error')
  assert.match(result.message, /outcome could not be confirmed/i)
  assert.match(result.message, /same operation identifier/i)
  assert.equal(result.key, key)
  assert.deepEqual(revalidations, [])
})
test('same-ID retry after rejected RPC promise succeeds without automatic retry', async () => {
  revalidations = []
  const operationIds = []
  let calls = 0
  const rpc = async (name, args) => {
    assert.equal(name, 'decide_interbranch_stock')
    operationIds.push(args.p_operation_id)
    calls += 1
    if (calls === 1) throw new Error('transport lost')
    return { data: { id, status: 'settled', contract_version: 'atomic-v1',
      requested_action: 'approve' }, error: null }
  }
  const decision = form({ operation: 'decide', decision: 'approve', quantity: '2' })
  const first = await submitTransfer('branch', initial, decision, rpc)
  assert.equal(first.status, 'error')
  assert.equal(first.key, key)
  assert.equal(calls, 1)
  assert.deepEqual(revalidations, [])
  const second = await submitTransfer('branch', first, decision, rpc)
  assert.equal(second.status, 'success')
  assert.notEqual(second.key, key)
  assert.deepEqual(operationIds, [key, key])
  assert.ok(revalidations.includes('/staff/inventory/transfers'))
})
test('unknown RPC outcome keeps the operation identifier for safe retry', async () => {
  const result = await submitTransfer('branch', initial, form({ operation: 'decide', decision: 'approve', quantity: '2' }),
    async () => ({ data: null, error: { code: 'XX000' } }))
  assert.equal(result.status, 'error')
  assert.equal(result.key, key)
})
test('stale transfer state is surfaced without changing the operation identifier', async () => {
  const result = await submitTransfer('branch', initial, form({ operation: 'decide', decision: 'approve', quantity: '2' }),
    async () => ({ data: null, error: { code: 'PT409' } }))
  assert.equal(result.status, 'error')
  assert.match(result.message, /Refresh and retry/)
  assert.equal(result.key, key)
})
