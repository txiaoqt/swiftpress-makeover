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
const loaded = { exports: {} }
new Function('exports', 'module', 'require', transpiled)(loaded.exports, loaded, name =>
  name === 'react' || name === 'react/jsx-runtime' || name === 'react-dom' ? require(name) : {})
const { thresholdPresentation } = loaded.exports

test('threshold displays configured package conversion while preserving its base value', () => {
  const item = { minimum_threshold: 250, base_unit: 'sheet', reporting_unit: 'ream', units_per_reporting_unit: 500 }
  assert.equal(thresholdPresentation(item), '0.5 ream (250 sheet base)')
  assert.equal(thresholdPresentation({ ...item, minimum_threshold: 1, units_per_reporting_unit: 3 }),
    'approximately 0.3333 ream (1 sheet base)')
})

test('missing or invalid conversion displays only the stored base value', () => {
  const item = { minimum_threshold: 25, base_unit: 'piece', reporting_unit: 'pack', units_per_reporting_unit: 100 }
  assert.equal(thresholdPresentation({ ...item, reporting_unit: null }), '25 piece')
  for (const factor of [0, -1, NaN, Infinity]) {
    assert.equal(thresholdPresentation({ ...item, units_per_reporting_unit: factor }), '25 piece')
  }
})

test('threshold submission remains explicitly in whole base units', () => {
  assert.match(source, /name="target_threshold" type="number" min=\{0\} max=\{9999999999\} step=\{1\}/)
  assert.match(source, /name="expected_threshold" value=\{item\.minimum_threshold\}/)
  assert.match(source, /New threshold \(\{unit\(item\.base_unit\)\} base unit\)/)
})
