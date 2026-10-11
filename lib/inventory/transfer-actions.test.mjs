import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { randomUUID } from 'node:crypto'
import test from 'node:test'
import ts from 'typescript'

const source = readFileSync(new URL('./transfer-actions.ts', import.meta.url), 'utf8')
const module = { exports: {} }
const code = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText
let revalidations = []
new Function('module', 'exports', 'require', code)(module, module.exports, name => {
  if (name === 'server-only') return {}
  if (name === 'node:crypto') return { randomUUID }
  if (name === 'next/cache') return { revalidatePath: path => revalidations.push(path) }
  throw new Error(`Unexpected dependency ${name}`)
})
const { submitTransfer } = module.exports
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
test('Branch Admin cannot invoke Super Admin approval through the shared action core', async () => {
  let called = false
  const result = await submitTransfer('branch', initial, form({ operation: 'decide', decision: 'approve', quantity: '2' }),
    async () => { called = true; return { data: { id }, error: null } })
  assert.equal(result.status, 'error')
  assert.equal(called, false)
})
test('invalid quantity and mismatched operation key fail before RPC dispatch', async () => {
  for (const data of [
    form({ operation: 'request', source_branch_id: branch, inventory_item_id: item, unit: 'ream', quantity: '1.5' }),
    form({ operation: 'dispatch', operation_id: randomUUID() }),
  ]) {
    let called = false
    const result = await submitTransfer('branch', initial, data,
      async () => { called = true; return { data: { id }, error: null } })
    assert.equal(result.status, 'error')
    assert.equal(called, false)
  }
})
test('Super Admin return requires a reason and physical evidence reference', async () => {
  for (const entries of [
    { operation: 'settle', resolution: 'return', quantity: '2', reason: 'Return' },
    { operation: 'settle', resolution: 'return', quantity: '2', evidence_reference: 'Receipt 1' },
  ]) {
    let called = false
    const result = await submitTransfer('super', initial, form(entries),
      async () => { called = true; return { data: { id }, error: null } })
    assert.equal(result.status, 'error')
    assert.equal(called, false)
  }
})
test('unknown RPC outcome keeps the operation identifier for safe retry', async () => {
  const result = await submitTransfer('branch', initial, form({ operation: 'dispatch' }),
    async () => ({ data: null, error: { code: 'XX000' } }))
  assert.equal(result.status, 'error')
  assert.equal(result.key, key)
})
test('stale transfer state is surfaced without changing the operation identifier', async () => {
  const result = await submitTransfer('branch', initial, form({ operation: 'receive' }),
    async () => ({ data: null, error: { code: 'PT409' } }))
  assert.equal(result.status, 'error')
  assert.match(result.message, /Refresh and retry/)
  assert.equal(result.key, key)
})
