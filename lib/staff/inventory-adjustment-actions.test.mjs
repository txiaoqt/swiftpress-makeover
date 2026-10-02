import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import { randomUUID } from 'node:crypto'

function load(path, dependencies) {
  const actionModule = { exports: {} }
  const source = readFileSync(new URL(path, import.meta.url), 'utf8')
  const output = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
  new Function('exports', 'module', 'require', output)(actionModule.exports, actionModule, name => {
    assert.ok(name in dependencies, `Unexpected dependency ${name}`)
    return dependencies[name]
  })
  return actionModule.exports
}
const branchId = '00000000-0000-4000-8000-000000195001'
const itemId = '00000000-0000-4000-8000-000000195002'
for (const role of ['branch', 'super']) {
  for (const scenario of [
    { name: 'base Increase', unit: 'sheet', quantity: '5', direction: 'increase', delta: '5' },
    { name: 'base Decrease', unit: 'sheet', quantity: '5', direction: 'decrease', delta: '-5' },
    { name: 'trusted package Increase', unit: 'ream', quantity: '2', direction: 'increase', delta: '1000' },
    { name: 'trusted package Decrease', unit: 'ream', quantity: '2', direction: 'decrease', delta: '-1000' },
    { name: 'tampered unit rejects', unit: 'bottle', quantity: '2' },
    { name: 'fractional selected quantity rejects', unit: 'ream', quantity: '1.5' },
    { name: 'fractional base conversion rejects without rounding', unit: 'ream', quantity: '1', conversion: 0.5 },
    { name: 'exact fractional conversion yields whole base', unit: 'ream', quantity: '2', conversion: 0.5, delta: '1' },
    { name: 'NULL reporting unit rejects package', unit: 'ream', quantity: '2', reporting: null },
  ]) {
    test(`${role} adjustment: ${scenario.name}`, async () => {
      const item = { inventory_item_id: itemId, base_unit: 'sheet', reporting_unit: scenario.reporting === null ? null : 'ream', units_per_reporting_unit: scenario.conversion ?? 500, item_is_active: true }
      const calls = []
      const supabase = { rpc: async (name, args) => {
        calls.push({ name, args })
        if (name.startsWith('get_')) return { data: role === 'branch' ? [item] : { items: [item] }, error: null }
        return { data: { branch_id: branchId, inventory_item_id: itemId, quantity_on_hand: 2000, already_applied: false }, error: null }
      } }
      const auth = async () => ({ supabase })
      const dependencies = { 'node:crypto': { randomUUID }, 'next/cache': { revalidatePath() {} } }
      dependencies[role === 'branch' ? '../../../lib/auth/branch-admin' : '../../../lib/auth/super-admin'] = role === 'branch' ? { requireBranchAdmin: auth } : { requireSuperAdmin: auth }
      // Isolate the action conversion from the separately tested snapshot parser.
      if (role === 'super') dependencies['../../../lib/super-admin/inventory-administration'] = { parseInventorySnapshot: value => value }
      const actions = load(role === 'branch' ? '../../app/staff/inventory/actions.ts' : '../../app/super-admin/inventory/actions.ts', dependencies)
      const key = randomUUID()
      const form = new FormData()
      for (const [name, value] of Object.entries({ branch_id: branchId, inventory_item_id: itemId, idempotency_key: key, adjustment_unit: scenario.unit, quantity: scenario.quantity, direction: scenario.direction ?? 'increase', adjustment_direction: scenario.direction ?? 'increase', reason: 'Stock correction', units_per_reporting_unit: '999999' })) form.set(name, value)
      const action = role === 'branch' ? actions.adjustBranchInventoryAction : actions.adjustSuperAdminInventoryAction
      const result = await action({ status: 'idle', message: '', idempotencyKey: key, quantityOnHand: null }, form)
      const mutations = calls.filter(call => call.name.startsWith('adjust_'))
      if (scenario.delta) {
        assert.equal(result.status, 'success')
        assert.equal(mutations.length, 1)
        assert.equal(mutations[0].args.p_quantity_delta, scenario.delta)
        assert.equal(mutations[0].args.p_reason, 'Stock correction')
        assert.equal(mutations[0].args.p_idempotency_key, key)
        assert.ok(calls[0].name.startsWith('get_'))
      } else {
        assert.equal(result.status, 'error')
        assert.equal(mutations.length, 0)
      }
    })
  }
}
