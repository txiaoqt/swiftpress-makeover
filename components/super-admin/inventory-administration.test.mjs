import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'

const require = createRequire(import.meta.url)
const ts = require('typescript')
const source = readFileSync('components/super-admin/inventory-administration.tsx', 'utf8')
const transpiled = ts.transpileModule(source, { compilerOptions: {
  module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX,
} }).outputText
const unitPresentation = await import('../../lib/inventory/unit-presentation.ts')
const loaded = { exports: {} }
new Function('exports', 'module', 'require', transpiled)(loaded.exports, loaded, name =>
  name.includes('unit-presentation') ? unitPresentation : name === 'react' || name === 'react/jsx-runtime' || name === 'react-dom' ? require(name) : {})
const { thresholdPresentation, thresholdInputValue } = loaded.exports

test('threshold displays configured package conversion while preserving its base value', () => {
  const item = { minimum_threshold: 250, base_unit: 'sheet', reporting_unit: 'ream', units_per_reporting_unit: 500 }
  assert.equal(thresholdPresentation(item), '250 sheets')
  assert.equal(thresholdPresentation({ ...item, minimum_threshold: 1, units_per_reporting_unit: 3 }),
    '1 sheet')
})

test('missing or invalid conversion displays only the stored base value', () => {
  const item = { minimum_threshold: 25, base_unit: 'piece', reporting_unit: 'pack', units_per_reporting_unit: 100 }
  assert.equal(thresholdPresentation({ ...item, reporting_unit: null }), '25 piece')
  for (const factor of [0, -1, NaN, Infinity]) {
    assert.equal(thresholdPresentation({ ...item, units_per_reporting_unit: factor }), '25 pieces')
  }
})

test('threshold form fixes the configured reporting unit and explains non-exact history', () => {
  assert.match(source, /type="hidden" name="threshold_unit" value=\{selectedUnit\}/)
  assert.doesNotMatch(source, /<select[^>]*name="threshold_unit"/)
  assert.match(source, /The stored threshold is not a whole/)
  assert.match(source, /name="target_threshold" type="number" min=\{0\} max=\{9999999999\} step=\{1\}/)
  assert.match(source, /name="expected_threshold" value=\{item\.minimum_threshold\}/)
  assert.match(source, /name="expected_conversion" value=\{item\.units_per_reporting_unit\}/)
})

test('threshold prefill requires an exact whole reporting quantity', () => {
  const item = { minimum_threshold: 1000, base_unit: 'sheet', reporting_unit: 'ream', units_per_reporting_unit: 500 }
  assert.equal(thresholdInputValue(item, 'sheet'), '1000')
  assert.equal(thresholdInputValue(item, 'ream'), '2')
  assert.equal(thresholdInputValue({ ...item, minimum_threshold: 250 }, 'ream'), '')
  assert.equal(thresholdInputValue({ ...item, minimum_threshold: 1, reporting_unit: null }, 'ream'), '')
  assert.equal(thresholdInputValue({ ...item, minimum_threshold: 381, base_unit: 'meter', reporting_unit: 'roll', units_per_reporting_unit: 0.3048 }, 'roll'), '1250')
  assert.equal(thresholdInputValue({ ...item, units_per_reporting_unit: 0 }, 'ream'), '')
})
