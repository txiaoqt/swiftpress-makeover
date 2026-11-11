import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const code = readFileSync(new URL('./package-transfer-read.ts', import.meta.url), 'utf8')
const compiled = ts.transpileModule(code, {
  fileName: 'package-transfer-read.ts',
  reportDiagnostics: true,
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual((compiled.diagnostics ?? [])
  .filter(d => d.category === ts.DiagnosticCategory.Error)
  .map(d => ts.flattenDiagnosticMessageText(d.messageText, '\n')), [])
const compiledModule = { exports: {} }
new Function('module', 'exports', 'require', compiled.outputText)(
  compiledModule, compiledModule.exports, () => { throw Error('Unexpected runtime import.') },
)
const { readPackageChoices: choices, readPackageReceipt: receipt } = compiledModule.exports
const transfer = '00000000-0000-4000-8000-000000000001'

test('missing protected source contract remains unavailable rather than verified', () => {
  assert.deepEqual(choices({ eligible: false }), { state: 'ineligible' })
  assert.throws(() => choices(null), /Invalid/)
})

test('source batch bigint identifiers are preserved as strings', () => {
  const result = choices({ eligible: true, version: 7, requested_base: 500,
    batches: [{batch_id:'922337203685477580',capacity:500,unopened:4,opened_base:0,unit:'ream'}] })
  assert.equal(result.state, 'available')
  assert.equal(result.batches[0].batch_id, '922337203685477580')
  assert.equal(result.requested_base, '500')
  assert.equal(result.version, 7)
})

test('tampered or duplicated source packages fail closed', () => {
  const row = {batch_id:'15',capacity:500,unopened:2,opened_base:0,unit:'ream'}
  for (const bad of [
    {eligible:true,batches:[row,row],version:1,requested_base:500},
    {eligible:true,batches:[{...row,batch_id:15}],version:1,requested_base:500},
    {eligible:true,batches:[{...row,unopened:-1}],version:1,requested_base:500},
    {eligible:true,batches:[{...row,capacity:'1e9'}],version:1,requested_base:500},
    {eligible:true,batches:[],version:-1,requested_base:500},
  ]) assert.throws(() => choices(bad), /Invalid/)
})

test('pending receipt only exposes exact immutable declared packages', () => {
  const parsed = receipt({ id:transfer,status:'awaiting_receipt',expected_version:5, selected_base:500,
    packages:[{capacity:500,remaining:500,count:1,unopened:true,unit:'ream'}] })
  assert.equal(parsed.state, 'record')
  assert.equal(parsed.status, 'awaiting_receipt')
  assert.equal(parsed.packages[0].remaining, '500')
  assert.equal(parsed.packages[0].unopened, true)
})

test('receipt with absent, invalid or fabricated contents fails safely', () => {
  assert.deepEqual(receipt(null), { state:'none' })
  assert.throws(() => receipt({id:transfer,status:'verified',expected_version:0,selected_base:500,
    packages:[{capacity:'NaN',remaining:500,count:1,unopened:true,unit:'ream'}]}), /Invalid/)
  assert.throws(() => receipt({id:transfer,status:'settled',expected_version:0,packages:[],selected_base:500}), /Invalid/)
})


test('durable physical discrepancy status remains readable without presenting a verified receipt', () => {
  const result = receipt({ id:transfer,status:'discrepancy_reported',
    expected_version:12,selected_base:500,
    packages:[{capacity:500,remaining:500,count:1,unopened:true,unit:'ream'}] })
  assert.equal(result.state, 'record')
  assert.equal(result.status, 'discrepancy_reported')
  assert.notEqual(result.status, 'verified')
})
