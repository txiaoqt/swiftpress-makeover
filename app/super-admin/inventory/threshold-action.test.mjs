import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'

const require = createRequire(import.meta.url)
const ts = require('typescript')
const source = readFileSync(new URL('./actions.ts', import.meta.url), 'utf8')
const branchId = '00000000-0000-4000-8000-000000195001'
const itemId = '00000000-0000-4000-8000-000000195002'

function actionFor(item, options = {}) {
  const calls = []
  let revalidated = false
  const supabase = { rpc: async (name, args) => {
    calls.push({ name, args })
    if (name === 'get_super_admin_inventory') return { data: {}, error: options.loadError ?? null }
    return options.mutationResult ?? { data: {
      branch_id: branchId, inventory_item_id: itemId,
      minimum_threshold: Number(args.p_quantity) * (args.p_unit === item.base_unit ? 1 : item.units_per_reporting_unit),
    }, error: null }
  } }
  const loaded = { exports: {} }
  const output = ts.transpileModule(source, { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022,
  } }).outputText
  new Function('exports', 'module', 'require', output)(loaded.exports, loaded, name => {
    if (name === 'node:crypto') return require(name)
    if (name === '@/web/invalidation') return { revalidatePath: () => { revalidated = true } }
    if (name === '../../../lib/auth/super-admin') return { requireSuperAdmin: async () => {
      if (options.authError) throw options.authError
      return { supabase }
    } }
    if (name === '../../../lib/super-admin/inventory-administration') {
      return { parseInventorySnapshot: () => ({ items: item ? [item] : [] }) }
    }
    throw new Error(`Unexpected dependency ${name}`)
  })
  return { action: loaded.exports.updateSuperAdminInventoryThresholdAction, calls, wasRevalidated: () => revalidated }
}

function form(item, quantity, selectedUnit = item.base_unit, overrides = {}) {
  const values = {
    branch_id: branchId, inventory_item_id: itemId, expected_threshold: '1',
    expected_base_unit: item.base_unit, expected_reporting_unit: item.reporting_unit ?? '',
    expected_conversion: String(item.units_per_reporting_unit),
    threshold_unit: selectedUnit, target_threshold: quantity, ...overrides,
  }
  const result = new FormData()
  for (const [key, value] of Object.entries(values)) result.set(key, value)
  return result
}

const baseItem = { inventory_item_id: itemId, item_is_active: true, base_unit: 'sheet',
  reporting_unit: 'ream', units_per_reporting_unit: 500 }

for (const scenario of [
  { name: 'base fallback', item: { ...baseItem, reporting_unit: null, units_per_reporting_unit: 1 }, quantity: '250', unit: 'sheet', target: '250' },
  { name: 'reporting reams', item: baseItem, quantity: '2', unit: 'ream', target: '1000' },
  { name: 'package packs', item: { ...baseItem, base_unit: 'piece', reporting_unit: 'pack', units_per_reporting_unit: 100 }, quantity: '3', unit: 'pack', target: '300' },
  { name: 'exact fractional ratio', item: { ...baseItem, base_unit: 'meter', reporting_unit: 'roll', units_per_reporting_unit: 0.3048 }, quantity: '1250', unit: 'roll', target: '381' },
  { name: 'zero reporting threshold', item: baseItem, quantity: '0', unit: 'ream', target: '0' },
]) {
  test(`${scenario.name} submits selected quantity and metadata to protected RPC`, async () => {
    const context = actionFor(scenario.item)
    const result = await context.action({ status: 'idle', message: '' }, form(scenario.item, scenario.quantity, scenario.unit))
    assert.equal(result.status, 'success')
    assert.deepEqual(context.calls.map(call => call.name), [
      'get_super_admin_inventory', 'set_super_admin_inventory_threshold_unit',
    ])
    assert.deepEqual(context.calls[1].args, {
      p_branch_id: branchId, p_inventory_item_id: itemId,
      p_expected_minimum_threshold: '1', p_quantity: scenario.quantity, p_unit: scenario.unit,
      p_expected_base_unit: scenario.item.base_unit, p_expected_reporting_unit: scenario.item.reporting_unit,
      p_expected_conversion: String(scenario.item.units_per_reporting_unit),
    })
    assert.equal(context.wasRevalidated(), true)
  })
}

for (const scenario of [
  { name: 'fractional selected quantity', quantity: '1.5', unit: 'ream' },
  { name: 'tampered base selection', quantity: '250', unit: 'sheet' },
  { name: 'unsupported unit', quantity: '1', unit: 'bottle' },
  { name: 'inexact whole Base conversion', quantity: '1', unit: 'roll', item: { ...baseItem, base_unit: 'meter', reporting_unit: 'roll', units_per_reporting_unit: 0.3048 } },
  { name: 'overflowing conversion', quantity: '9999999999', unit: 'ream' },
  { name: 'removed reporting unit', quantity: '1', unit: 'ream', item: { ...baseItem, reporting_unit: null, units_per_reporting_unit: 1 } },
  { name: 'unsupported zero conversion', quantity: '1', unit: 'ream', item: { ...baseItem, units_per_reporting_unit: 0 } },
  { name: 'stale conversion', quantity: '1', unit: 'ream', overrides: { expected_conversion: '600' } },
  { name: 'stale reporting unit', quantity: '1', unit: 'ream', overrides: { expected_reporting_unit: 'pack' } },
]) {
  test(`${scenario.name} fails before protected threshold mutation`, async () => {
    const item = scenario.item ?? baseItem
    const context = actionFor(item)
    const result = await context.action({ status: 'idle', message: '' }, form(item, scenario.quantity, scenario.unit, scenario.overrides))
    assert.equal(result.status, 'error')
    assert.deepEqual(context.calls.map(call => call.name), scenario.name === 'fractional selected quantity'
      ? [] : ['get_super_admin_inventory'])
    assert.equal(context.wasRevalidated(), false)
  })
}

test('inactive item and unavailable inventory fail before mutation', async () => {
  for (const item of [null, { ...baseItem, item_is_active: false }]) {
    const context = actionFor(item)
    const result = await context.action({ status: 'idle', message: '' }, form(baseItem, '1', 'ream'))
    assert.equal(result.status, 'error')
    assert.equal(context.calls.length, 1)
  }
})

test('protected threshold permission failure is preserved', async () => {
  const context = actionFor(baseItem, { mutationResult: { data: null, error: { code: '42501' } } })
  const result = await context.action({ status: 'idle', message: '' }, form(baseItem, '1', 'ream'))
  assert.equal(result.status, 'error')
  assert.match(result.message, /Super Admin access/)
  assert.equal(context.wasRevalidated(), false)
})

test('reporting-unit round trip preserves the expected Base threshold', async () => {
  const context = actionFor(baseItem)
  const result = await context.action({ status: 'idle', message: '' },
    form(baseItem, '2', 'ream', { expected_threshold: '1000' }))
  assert.equal(result.status, 'success')
  assert.equal(context.calls[1].args.p_expected_minimum_threshold, '1000')
  assert.equal(context.calls[1].args.p_quantity, '2')
})

test('malformed protected threshold response fails closed', async () => {
  const context = actionFor(baseItem, { mutationResult: { data: { minimum_threshold: 500 }, error: null } })
  const result = await context.action({ status: 'idle', message: '' }, form(baseItem, '1', 'ream'))
  assert.equal(result.status, 'error')
  assert.equal(context.wasRevalidated(), false)
})

test('authorization runs before inventory or threshold RPCs', async () => {
  const context = actionFor(baseItem, { authError: new Error('Unauthorized') })
  await assert.rejects(context.action({ status: 'idle', message: '' }, form(baseItem, '1', 'ream')), /Unauthorized/)
  assert.equal(context.calls.length, 0)
})

test('Base-unit FormData tampering reports the fixed Reporting/Package contract', async () => {
  const context = actionFor(baseItem)
  const result = await context.action({ status: 'idle', message: '' }, form(baseItem, '250', 'sheet'))
  assert.deepEqual(result, { status: 'error', message: 'Use the configured Reporting/Package threshold unit.' })
  assert.deepEqual(context.calls.map(call => call.name), ['get_super_admin_inventory'])
})

for (const code of ['PGRST202', '42883', 'PT409', '42501', 'XX000']) {
  test(`threshold ${code} fails without fallback mutation or revalidation`, async () => {
    const context = actionFor(baseItem, { mutationResult: { data: null, error: { code } } })
    const result = await context.action({ status: 'idle', message: '' }, form(baseItem, '1', 'ream'))
    assert.equal(result.status, 'error')
    assert.equal(context.calls.length, 2)
    assert.equal(context.calls[1].name, 'set_super_admin_inventory_threshold_unit')
    assert.equal(context.wasRevalidated(), false)
    assert.equal(result.message.includes('temporarily unavailable'), ['PGRST202', '42883'].includes(code))
  })
}
