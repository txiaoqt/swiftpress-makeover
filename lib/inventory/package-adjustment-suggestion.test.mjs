import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const source = readFileSync(new URL('./package-adjustment-suggestion.ts', import.meta.url), 'utf8')
const transpiled = ts.transpileModule(source, {
  fileName: 'package-adjustment-suggestion.ts',
  reportDiagnostics: true,
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual((transpiled.diagnostics ?? [])
  .filter(d => d.category === ts.DiagnosticCategory.Error)
  .map(d => ts.flattenDiagnosticMessageText(d.messageText, '\n')), [])
const testModule = { exports: {} }
new Function('module', 'exports', 'require', transpiled.outputText)(
  testModule, testModule.exports, () => { throw Error('Unexpected runtime import') },
)
const { suggestPackagesAfterDecrease: suggest } = testModule.exports

const original = Object.freeze({
  inventory_item_id: '00000000-0000-4000-8000-000000000001',
  quantity_on_hand: 1843,
  base_unit: 'sheet',
  reporting_unit: 'ream',
  units_per_reporting_unit: 500,
  logical_packages: { contract_version: 1, status: 'verified', version: 7 },
  physical_package_details: {
    contract_version: 1, version: 7, verified_at: '2026-11-11T01:00:00Z',
    capacities: [{ unit: 'ream', capacity: '500', unopened: 3, opened_count: 1, opened_base: '343' }],
  },
})
const item = changes => ({
  ...original, ...changes,
  logical_packages: { ...original.logical_packages, ...(changes?.logical_packages ?? {}) },
  physical_package_details: { ...original.physical_package_details, ...(changes?.physical_package_details ?? {}) },
})

test('subtracts printed sheets from known opened stock first and leaves sealed stock untouched', () => {
  assert.deepEqual(suggest(item(), '143', 'sheet'), [
    { kind: 'opened', capacity: '500', count: '', remaining: '200' },
    { kind: 'unopened', capacity: '500', count: '3', remaining: '' },
  ])
})

test('full removal reduces only verified groups and can reach a true zero', () => {
  assert.deepEqual(suggest(item(), '843', 'sheet'), [
    { kind: 'unopened', capacity: '500', count: '2', remaining: '' },
  ])
  assert.deepEqual(suggest(item(), '1843', 'sheet'), [])
})

test('whole reporting-unit removal traces partial use without fabricating a sealed count', () => {
  assert.deepEqual(suggest(item(), '1', 'ream'), [
    { kind: 'opened', capacity: '500', count: '', remaining: '343' },
    { kind: 'unopened', capacity: '500', count: '2', remaining: '' },
  ])
})

test('unverified or missing/mismatched package evidence never produces a proposed verified count', () => {
  assert.equal(suggest(item({ logical_packages: { status: 'unresolved' } }), '1', 'sheet'), null)
  assert.equal(suggest(item({ physical_package_details: { version: 8 } }), '1', 'sheet'), null)
  assert.equal(suggest(item({ physical_package_details: { capacities: [] } }), '1', 'sheet'), null)
  assert.equal(suggest(item({ physical_package_details: { capacities: [
    { unit: 'ream', capacity: '500', unopened: 3, opened_count: 1, opened_base: '340' },
  ] } }), '1', 'sheet'), null)
})

test('aggregated multi-opened packages and invalid quantities fail closed', () => {
  const ambiguous = item({ quantity_on_hand: 1500, physical_package_details: {
    capacities: [{ unit: 'ream', capacity: '500', unopened: 2, opened_count: 2, opened_base: '500' }],
  } })
  assert.equal(suggest(ambiguous, '1', 'sheet'), null)
  for (const q of ['0', '-1', '1.5', '', 'abc', '1844', '99999999999'])
    assert.equal(suggest(item(), q, 'sheet'), null, q)
  assert.equal(suggest(item(), '1', 'pack'), null)
})

test('draft output never declares physical verification or mutates source evidence', () => {
  const before = JSON.stringify(item())
  const current = item()
  assert.ok(Array.isArray(suggest(current, '1', 'sheet')))
  assert.equal(JSON.stringify(current), before)
  const ui = readFileSync(new URL('../../components/super-admin/adjustment-package-evidence.tsx', import.meta.url), 'utf8')
  assert.match(ui, /Suggest remaining packages from verified records/)
  assert.match(ui, /not proof of actual physical contents/)
  assert.match(ui, /setConfirmed\(false\)/)
  assert.match(ui, /physically_verified/)
})
