import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'

const require = createRequire(import.meta.url)
function load(path, dependencies = {}) {
  const source = readFileSync(new URL(path, import.meta.url), 'utf8')
  const testModule = { exports: {} }
  const code = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
  new Function('module', 'exports', 'require', code)(testModule, testModule.exports, name => name in dependencies ? dependencies[name] : require(name))
  return testModule.exports
}
const unit = load('./unit-presentation.ts')
const item = { code: 'black_ink', baseUnit: 'milliliter', reportingUnit: 'bottle', unitsPerReportingUnit: 65, quantityOnHand: 195, minimumThreshold: 65 }
const intent = { basis: 'package', quantity: 1, selected_unit: 'bottle', current_base: 65 }
test('display counts unopened bottles, independently of active contents and current capacity', () => {
  for (const [quantityOnHand, unopened] of [[195, 3], [194.5, 2], [130, 2], [129.5, 1], [314.65, 4]]) {
    assert.equal(unit.inkBottlePresentation({ ...item, quantityOnHand, unitsPerReportingUnit: 75, logicalBottles: { status: 'verified', version: 1, unopened } }), `${unopened} ${unopened === 1 ? 'bottle' : 'bottles'}`)
  }
  assert.equal(unit.inkBottlePresentation({ ...item, logicalBottles: { status: 'verified', version: 1, unopened: 1 } }), '1 bottle')
  assert.equal(unit.inkBottlePresentation({ ...item, quantityOnHand: 0, logicalBottles: { status: 'verified', version: 1, unopened: 0 } }), '0 bottles')
})
test('missing or unresolved accounting never divides legacy mL by the latest capacity', () => {
  assert.equal(unit.inkBottlePresentation(item), 'UNRESOLVED (195 mL)')
  assert.equal(unit.inkBottlePresentation({ ...item, logicalBottles: { status: 'unresolved', version: 2, unopened: null } }), 'UNRESOLVED (195 mL)')
  assert.equal(unit.inkBottlePresentation({ ...item, code: 'a4_bond_paper' }), null)
})
test('verified package threshold follows current capacity and selected whole count', () => {
  assert.equal(unit.inventoryThresholdPresentation({ ...item, thresholdIntent: intent }), '1 bottle (65 mL)')
  assert.equal(unit.inventoryThresholdPresentation({ ...item, minimumThreshold: 75, unitsPerReportingUnit: 75, thresholdIntent: { ...intent, current_base: 75 } }), '1 bottle (75 mL)')
  assert.equal(unit.inventoryThresholdPresentation({ ...item, minimumThreshold: 150, unitsPerReportingUnit: 75, thresholdIntent: { ...intent, quantity: 2, current_base: 150 } }), '2 bottles (150 mL)')
  assert.equal(unit.inventoryThresholdPresentation({ ...item, minimumThreshold: 0, thresholdIntent: { ...intent, quantity: 0, current_base: 0 } }), '0 bottles (0 mL)')
})
test('Base threshold is never relabeled and unverified intent remains unresolved', () => {
  assert.equal(unit.inventoryThresholdPresentation({ ...item, thresholdIntent: { ...intent, basis: 'base', selected_unit: 'milliliter', quantity: 65 } }), '65 mL')
  for (const thresholdIntent of [undefined, null, { basis: 'legacy' }, { ...intent, current_base: 75 }]) {
    assert.equal(unit.inventoryThresholdPresentation({ ...item, thresholdIntent }), '65 mL (threshold intent unresolved)')
  }
})
test('malformed present accounting fails closed', () => {
  for (const value of [null, {}, { status: 'verified', version: 1, unopened: -1 }, { status: 'unresolved', version: 1, unopened: 3 }]) assert.throws(() => unit.parseBottleAccounting(value))
  assert.throws(() => unit.parseThresholdIntent({ basis: 'package', quantity: 1.5 }))
})
test('Branch Admin projection retains authoritative accounting and intent', () => {
  const photo = load('./photo-paper.ts')
  const stock = load('./stock-presentation.ts', { './unit-presentation': unit, './photo-paper': photo })
  const { parseBranchInventory } = load('../staff/branch-inventory-read.ts', { '../inventory/unit-presentation': unit, '../inventory/photo-paper': photo, '../inventory/stock-presentation': stock })
  const logical_bottles = { status: 'verified', version: 7, unopened: 2 }
  const parsed = parseBranchInventory([{ inventory_item_id: 'ink', code: 'black_ink', display_name: 'Black', category: 'ink_toner', base_unit: 'milliliter', reporting_unit: 'bottle', units_per_reporting_unit: 65, quantity_on_hand: 194.5, minimum_threshold: 65, logical_bottles, threshold_intent: intent }])[0]
  assert.deepEqual(parsed.logicalBottles, logical_bottles)
  assert.deepEqual(parsed.thresholdIntent, intent)
  assert.equal(unit.inkBottlePresentation(parsed), '2 bottles')
})
