import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import { randomUUID } from 'node:crypto'

function load(path, dependencies) {
  const actionModule = { exports: {} }
  const source = readFileSync(new URL(path, import.meta.url), 'utf8')
  const output = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
  new Function('exports', 'module', 'require', output)(actionModule.exports, actionModule, name => {
    if (!(name in dependencies) && name.startsWith('.')) {
      const target = new URL(name + '.ts', new URL(path, import.meta.url))
      if (existsSync(target)) return load(target, dependencies)
    }
    assert.ok(name in dependencies, `Unexpected dependency ${name}`)
    return dependencies[name]
  })
  return actionModule.exports
}
const branchId = '00000000-0000-4000-8000-000000195001'
const itemId = '00000000-0000-4000-8000-000000195002'
test('Branch Admin inventory has no exported mutation action module', () => {
  assert.equal(existsSync(new URL('../../app/staff/inventory/actions.ts', import.meta.url)), false)
})

for (const role of ['super']) {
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
    { name: 'physical meter Roll Increase', base: 'meter', reporting: 'roll', version: 1, unit: 'roll', quantity: '1', conversion: 2.5, delta: '2.5' },
    { name: 'physical meter Roll Decrease', base: 'meter', reporting: 'roll', version: 1, unit: 'roll', quantity: '1', direction: 'decrease', conversion: 2.5, delta: '-2.5' },
    { name: 'physical milliliter package Increase', base: 'milliliter', reporting: 'pack', version: 1, unit: 'pack', quantity: '1', conversion: 2.5, delta: '2.5' },
    { name: 'physical exact four-decimal meter conversion', base: 'meter', reporting: 'roll', version: 1, unit: 'roll', quantity: '1', conversion: 2.5001, delta: '2.5001' },
    { name: 'physical excess precision rejects without rounding', base: 'meter', reporting: 'roll', version: 1, unit: 'roll', quantity: '1', conversion: 2.50001 },
    { name: 'physical fractional Human quantity rejects', base: 'meter', reporting: 'roll', version: 1, unit: 'roll', quantity: '1.5', conversion: 2.5 },
    { name: 'physical invalid unit rejects', base: 'meter', reporting: 'roll', version: 1, unit: 'bottle', quantity: '1', conversion: 2.5 },
    { name: 'physical whole-stock fractional conversion rejects', version: 1, unit: 'ream', quantity: '1', conversion: 0.5 },
    { name: 'legacy meter retains whole-base restriction', base: 'meter', reporting: 'roll', unit: 'roll', quantity: '1', conversion: 2.5 },
  ]) {
    test(`${role} adjustment: ${scenario.name}`, async () => {
      const item = { inventory_item_id: itemId, base_unit: scenario.base ?? 'sheet', reporting_unit: scenario.reporting === null ? null : scenario.reporting ?? 'ream', units_per_reporting_unit: scenario.conversion ?? 500, item_is_active: true, ...(scenario.version ? { unit_contract_version: scenario.version } : {}) }
      const calls = []
      const supabase = { rpc: async (name, args) => {
        calls.push({ name, args })
        if (name.startsWith('get_')) return { data: role === 'branch' ? [item] : { items: [item] }, error: null }
        return { data: { branch_id: branchId, inventory_item_id: itemId, quantity_on_hand: 2000, already_applied: false }, error: null }
      } }
      const auth = async () => ({ supabase, branchId })
      const dependencies = { 'node:crypto': { randomUUID }, '@/web/invalidation': { revalidatePath() {} } }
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
        if (scenario.version === 1) {
          assert.equal(mutations[0].name, 'adjust_physical_inventory_unit')
          assert.equal(mutations[0].args.p_branch_id, branchId)
          assert.equal(mutations[0].args.p_item_id, itemId)
          assert.equal(mutations[0].args.p_unit, scenario.unit)
          assert.equal(mutations[0].args.p_quantity, scenario.quantity)
          assert.equal(mutations[0].args.p_direction, scenario.direction ?? 'increase')
          assert.equal(mutations[0].args.p_request_id, key)
          assert.equal(Object.keys(mutations[0].args).length, 7)
        } else {
          assert.equal(mutations[0].args.p_quantity_delta, scenario.delta)
          assert.equal(mutations[0].args.p_idempotency_key, key)
        }
        assert.equal(mutations[0].args.p_reason, 'Stock correction')
        assert.ok(calls[0].name.startsWith('get_'))
      } else {
        assert.equal(result.status, 'error')
        assert.equal(mutations.length, 0)
      }
    })
  }
}

for (const scenario of [
  { name: 'stale package conversion', reporting: 'ream', conversion: 600, expectedUnit: 'ream', expectedConversion: '500', status: 'error' },
  { name: 'stale package unit', reporting: 'pack', conversion: 500, expectedUnit: 'ream', expectedConversion: '500', status: 'error' },
  { name: 'NULL reporting unit uses base', reporting: null, conversion: 1, expectedUnit: 'sheet', expectedConversion: '1', status: 'success' },
]) {
  test(`Super Admin fixed restock: ${scenario.name}`, async () => {
    const calls = []
    const item = { inventory_item_id: itemId, base_unit: 'sheet', reporting_unit: scenario.reporting,
      units_per_reporting_unit: scenario.conversion, item_is_active: true, unit_contract_version: 1 }
    const supabase = { rpc: async (name, args) => {
      calls.push({ name, args })
      return name.startsWith('get_') ? { data: { items: [item] }, error: null }
        : { data: { branch_id: branchId, inventory_item_id: itemId, quantity_on_hand: 2, quantity_added: scenario.reporting ? scenario.conversion : 1, already_applied: false }, error: null }
    } }
    const actions = load('../../app/super-admin/inventory/actions.ts', {
      'node:crypto': { randomUUID }, '@/web/invalidation': { revalidatePath() {} },
      '../../../lib/auth/super-admin': { requireSuperAdmin: async () => ({ supabase }) },
      '../../../lib/super-admin/inventory-administration': { parseInventorySnapshot: value => value },
    })
    const key = randomUUID()
    const form = new FormData()
    for (const [name, value] of Object.entries({ branch_id: branchId, inventory_item_id: itemId,
      idempotency_key: key, quantity: '1', expected_restock_unit: scenario.expectedUnit,
      expected_base_unit: 'sheet', expected_conversion: scenario.expectedConversion })) form.set(name, value)
    const result = await actions.restockSuperAdminInventoryAction({ status: 'idle', message: '', idempotencyKey: key }, form)
    assert.equal(result.status, scenario.status)
    const mutations = calls.filter(call => call.name === 'restock_physical_inventory_unit')
    assert.equal(mutations.length, scenario.status === 'success' ? 1 : 0)
    if (mutations.length) assert.equal(mutations[0].args.p_unit, 'sheet')
  })
}

// Exercise the real Super Admin runtime parser, not the isolated conversion stub.
for (const role of ['super']) {
  for (const operation of ['restock', 'adjustment']) {
    for (const capability of [{ label: 'absent' }, { label: 'numeric 1', value: 1 },
      { label: 'numeric 2', value: 2 }, { label: 'string 1', value: '1' }, { label: 'null', value: null },
      { label: 'zero', value: 0 }, { label: 'boolean', value: true }, { label: 'object', value: {} }, { label: 'array', value: [] }]) {
      test(`${role} ${operation} capability: ${capability.label}`, async () => {
        const item = { branch_id: branchId, branch_name: 'QA', branch_is_active: true,
          inventory_item_id: itemId, code: 'paper', display_name: 'QA paper', category: 'paper',
          base_unit: 'sheet', reporting_unit: 'ream', units_per_reporting_unit: 500,
          item_is_active: true, item_is_provisional: false, quantity_on_hand: 2000,
          minimum_threshold: 1, is_low_stock: false, stock_status: 'in_stock',
          ...(Object.hasOwn(capability, 'value') ? { unit_contract_version: capability.value } : {}) }
        const snapshot = { selected_branch_id: branchId, branches: [{ id: branchId, name: 'QA', address: 'QA', is_active: true }], items: [item],
          summary: { branch_count: 1, balance_row_count: 1, active_item_balance_count: 1, low_stock_count: 0, out_of_stock_count: 0 } }
        const calls = []
        const supabase = { rpc: async (name, args) => {
          calls.push({ name, args })
          if (name.startsWith('get_')) return { data: role === 'branch' ? [item] : snapshot, error: null }
          return { data: { branch_id: branchId, inventory_item_id: itemId, quantity_on_hand: 2002, quantity_added: 2, already_applied: false }, error: null }
        } }
        const auth = async () => ({ supabase, branchId })
        const parser = load('../super-admin/inventory-administration.ts', { 'server-only': {}, '../auth/super-admin': { requireSuperAdmin: auth } })
        const valid = capability.label === 'absent' || capability.value === 1
        if (role === 'super') {
          if (valid) assert.equal(parser.parseInventorySnapshot(snapshot, branchId).items[0], item)
          else assert.throws(() => parser.parseInventorySnapshot(snapshot, branchId))
        }
        const dependencies = { 'node:crypto': { randomUUID }, '@/web/invalidation': { revalidatePath() {} },
          '../../../lib/auth/branch-admin': { requireBranchAdmin: auth }, '../../../lib/auth/super-admin': { requireSuperAdmin: auth },
          '../../../lib/super-admin/inventory-administration': parser }
        const actions = load(role === 'branch' ? '../../app/staff/inventory/actions.ts' : '../../app/super-admin/inventory/actions.ts', dependencies)
        const key = randomUUID(); const form = new FormData()
        for (const [name, value] of Object.entries({ branch_id: branchId, inventory_item_id: itemId, idempotency_key: key,
          stock_unit: 'sheet', expected_restock_unit: 'ream', expected_base_unit: 'sheet', expected_conversion: '500',
          adjustment_unit: 'sheet', quantity: '2', direction: 'increase', adjustment_direction: 'increase', reason: 'QA count' })) form.set(name, value)
        const action = operation === 'restock' ? (role === 'branch' ? actions.restockBranchInventoryAction : actions.restockSuperAdminInventoryAction)
          : (role === 'branch' ? actions.adjustBranchInventoryAction : actions.adjustSuperAdminInventoryAction)
        const result = await action({ status: 'idle', message: '', idempotencyKey: key, quantityOnHand: null }, form)
        const mutations = calls.filter(call => !call.name.startsWith('get_'))
        assert.equal(result.status, valid ? 'success' : 'error')
        assert.equal(mutations.length, valid ? 1 : 0)
        if (valid) assert.equal(mutations[0].name, capability.value === 1
          ? (operation === 'restock' ? 'restock_physical_inventory_unit' : 'adjust_physical_inventory_unit')
          : (operation === 'restock' ? (role === 'branch' ? 'restock_branch_inventory' : 'restock_super_admin_branch_inventory')
            : (role === 'branch' ? 'adjust_branch_inventory' : 'adjust_super_admin_branch_inventory')))
        if (valid && operation === 'restock') {
          if (capability.value === 1) assert.equal(mutations[0].args.p_unit, 'ream')
          else assert.equal(mutations[0].args.p_quantity, '1000')
        }
      })
    }
  }
}
