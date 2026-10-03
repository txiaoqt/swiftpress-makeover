import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'
const require = createRequire(import.meta.url)
function load(path, dependencies) {
  const testModule = { exports: {} }
  const source = readFileSync(new URL(path, import.meta.url), 'utf8')
  const code = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } }).outputText
  new Function('module','exports','require',code)(testModule,testModule.exports,name => name in dependencies ? dependencies[name] : require(name))
  return testModule.exports
}
const units = load('./unit-presentation.ts', {})
for (const [unit, singular, plural] of [['square_foot','square foot','square feet'],['linear_foot','linear foot','linear feet'],['sheet','sheet','sheets'],['piece','piece','pieces'],['meter','meter','meters'],['milliliter','milliliter','milliliters'],['pack','package','packages']]) {
  test(`${unit} formats physical singular and plural`, () => {
    assert.equal(units.inventoryUnit(unit,1),singular)
    assert.equal(units.inventoryUnit(unit,2),plural)
    assert.equal(units.inventoryUnit(unit,0.6),plural)
  })
}
test('restock units retain Base and configured Package without duplicates', () => {
  assert.deepEqual(units.restockUnits('piece','piece'),['piece'])
  assert.deepEqual(units.restockUnits('square_foot',null),['square_foot'])
  assert.deepEqual(units.restockUnits('sheet','ream'),['sheet','ream'])
})
test('formatting keeps meaningful decimals and removes trailing zeros', () => {
  assert.equal(units.inventoryQuantity(25000.0000),'25,000')
  assert.equal(units.inventoryQuantity(99.4000),'99.4')
  assert.equal(units.inventoryQuantity(0.6000),'0.6')
  assert.equal(units.inventoryQuantity(3.0480),'3.048')
})
for (const code of ['PGRST202','42883']) {
  test(`baseline capability absence ${code} returns unavailable`, async () => {
    const api = load('../super-admin/physical-inventory-configuration.ts', { 'server-only': {}, '../auth/super-admin': { requireSuperAdmin: async () => ({ supabase: { rpc: async () => ({ error: { code }, data: null }) } }) } })
    assert.equal(await api.getPhysicalInventoryConfiguration(),null)
  })
}
test('unexpected capability errors and malformed present responses fail closed', async () => {
  for (const response of [{ error: { code: '42501' } }, { data: { version: 1, items: [] }, error: null }]) {
    const api = load('../super-admin/physical-inventory-configuration.ts', { 'server-only': {}, '../auth/super-admin': { requireSuperAdmin: async () => ({ supabase: { rpc: async () => response } }) } })
    await assert.rejects(() => api.getPhysicalInventoryConfiguration())
  }
})
test('actions do not call an additive mutation against baseline capability', async () => {
  const calls = []
  const actions = load('../../app/super-admin/configuration/physical-inventory-actions.ts', {
    'next/cache': { revalidatePath() {} },
    '../../../lib/auth/super-admin': { requireSuperAdmin: async () => ({ supabase: { rpc: async name => { calls.push(name); return {} } } }) },
    '../../../lib/super-admin/physical-inventory-configuration': { getPhysicalInventoryConfiguration: async () => null },
  })
  const state = await actions.configurePrinterInkAction({ status: 'idle', message: '' },new FormData())
  assert.equal(state.status,'error')
  assert.equal(calls.length,0)
})
test('configuration rejects an unapproved container before mutation', async () => {
  const calls = []
  const actions = load('../../app/super-admin/configuration/physical-inventory-actions.ts', {
    'next/cache': { revalidatePath() {} },
    '../../../lib/auth/super-admin': { requireSuperAdmin: async () => ({ supabase: { rpc: async name => { calls.push(name); return {} } } }) },
    '../../../lib/super-admin/physical-inventory-configuration': { getPhysicalInventoryConfiguration: async () => ({ items: [],branches: [],photo_sizes: [] }) },
  })
  const form = new FormData(); form.set('pool','standard'); form.set('request_id','00000000-0000-4000-8000-000000196901'); form.set('black_ink_container_type','roll')
  assert.equal((await actions.configurePrinterInkAction({ status: 'idle', message: '' },form)).status,'error')
  assert.deepEqual(calls,[])
})

const printing = load('../../components/super-admin/physical-inventory-printing.tsx', {
  react: { ...React, useActionState: (_action, initial) => [initial, () => {}, false] },
  '../../app/super-admin/configuration/physical-inventory-actions': { configurePrinterInkAction() {}, updateInventoryPackageAction() {} },
  '../../lib/inventory/unit-presentation': units,
}).PhysicalInventoryPrinting
const documentCodes = ['short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper',
  'a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper']
const inkCodes = ['black_ink','cyan_ink','magenta_ink','yellow_ink']
function renderPrinting(active) {
  const codes = [...documentCodes,'lamination_unit','tarpaulin_eyelets','tarpaulin_hem_tape_meter',
    'a4_matte_photo_paper','a4_glossy_photo_paper',...inkCodes,...inkCodes.map(code => `tarpaulin_${code}`)]
  const configuration = { version: 1, branches: [], rules: [], photo_sizes: [], items: codes.map((code,index) => ({
    id: `00000000-0000-4000-8000-${String(index + 1).padStart(12,'0')}`, code, display_name: code, category: 'paper',
    is_active: code.includes('ink') ? active : true, base_unit: code.includes('ink') ? 'milliliter' : code.includes('hem_tape') ? 'meter' : 'sheet',
    reporting_unit: code.includes('ink') ? 'bottle' : 'ream', units_per_reporting_unit: 100,
  })) }
  const html = renderToStaticMarkup(React.createElement(printing, { configuration, requestIds: { standard: 'standard', tarpaulin: 'tarpaulin' } }))
  // Split at real section boundaries; ink options elsewhere cannot satisfy unit assertions.
  const [inkSection, unitSection] = html.split('<section id="inventory-units"')
  return { inkSection, unitSection, configuration }
}
test('Inventory Units renders exactly the approved non-ink package editors', () => {
  const { unitSection, configuration } = renderPrinting(true)
  const expected = [...documentCodes,'lamination_unit','tarpaulin_eyelets','tarpaulin_hem_tape_meter']
  assert.deepEqual([...unitSection.matchAll(/name="inventory_item_id" value="([^"]+)"/g)].map(match => configuration.items.find(item => item.id === match[1]).code),expected)
})
for (const pool of ['standard','tarpaulin']) {
  test(`active ${pool} ink maintains containers only under its Ink Configuration section`, () => {
    const { inkSection, unitSection, configuration } = renderPrinting(true)
    const label = pool === 'standard' ? 'Standard' : 'Tarpaulin'
    const controls = inkSection.match(new RegExp(`<div class="mt-4" aria-label="${label} ink container maintenance">([\\s\\S]*?)</div>`))[1]
    const codes = inkCodes.map(code => pool === 'standard' ? code : `tarpaulin_${code}`)
    assert.deepEqual([...controls.matchAll(/name="inventory_item_id" value="([^"]+)"/g)].map(match => configuration.items.find(item => item.id === match[1]).code),codes)
    assert.equal([...controls.matchAll(/name="reporting_unit"/g)].length,4)
    for (const option of ['bottle','pack','cartridge']) assert.equal([...controls.matchAll(new RegExp(`value="${option}"`,'g'))].length,4)
    const capacities = [...controls.matchAll(/<input\b[^>]*>/g)].map(match => match[0]).filter(input => input.includes('name="capacity"'))
    assert.equal(capacities.length,4)
    for (const input of capacities) { assert.match(input, /step="1"/); assert.match(input, /min="1"/) }
    for (const code of codes) assert.ok(!unitSection.includes(code))
  })
}
