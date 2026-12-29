import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'

const require = createRequire(import.meta.url)
// Frozen package comparison uses its committed release; current presentation is
// covered by tests/controlled-corrections and stock-presentation tests.
const read = path => execFileSync('git',['show','3bf41a9d5f196359940548fd2660bae61ffe964f:'+path],{encoding:'utf8'}).replace(/\r\n/g,'\n')
const baseline = path => execFileSync('git', ['show', '71404f5c830c6a67baf1c1c6cc84fb0fbe796787:' + path], { encoding: 'utf8' })
function load(source, dependencies = {}) {
  const loaded = { exports: {} }
  const output = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } }).outputText
  new Function('exports', 'module', 'require', output)(loaded.exports, loaded, name => {
    if (name in dependencies) return dependencies[name]
    if (['react', 'react/jsx-runtime', 'react-dom'].includes(name)) return require(name)
    throw new Error('Unexpected dependency: ' + name)
  })
  return loaded.exports
}
const unit = load(read('lib/inventory/unit-presentation.ts'))
const pricingPath = 'components/super-admin/standard-pricing-groups.tsx'
const inventoryPath = 'components/super-admin/inventory-administration.tsx'
const cardPath = 'app/staff/inventory/inventory-restock-card.tsx'
const notice = ({ children }) => React.createElement('p', null, children)
const pricingDeps = { 'next/navigation': { useRouter: () => ({ refresh() {} }) }, '../../app/super-admin/configuration/standard-pricing-actions': {}, '../ui/status-notice': { StatusNotice: notice } }

test('B&W shares one responsive outer container; all independent forms match baseline', () => {
  const current = load(read(pricingPath), pricingDeps).StandardPricingGroups
  const original = load(baseline(pricingPath), pricingDeps).StandardPricingGroups
  const groups = ['bw_base', 'bw_visual', 'colored'].map((group, index) => ({ group, paper_size: group === 'colored' ? 'a4' : null, base: 2, surcharge: 1,
    rates: Array.from({ length: group === 'bw_visual' ? 3 : 4 }, (_, n) => ({ id: String(index) + n, amount: 2 + n, is_provisional: index === 1 })) }))
  const props = { pricing: { version: 1, groups }, rates: [{ id: 'fixed', service_code: 'bw_print', coverage_tier_id: 'logo', amount: 1 }], tiers: [{ id: 'logo', tier_code: 'bw_logo', display_name: 'Logo' }] }
  const html = renderToStaticMarkup(React.createElement(current, props))
  const before = renderToStaticMarkup(React.createElement(original, props))
  assert.equal((html.match(/<article/g) ?? []).length, 2)
  const bw = html.match(/<article aria-label="B&amp;W Print Pricing"[\s\S]*?<\/article>/)[0]
  assert.match(bw, /lg:grid-cols-2/)
  assert.match(bw, /B&amp;W Base Page Pricing/)
  assert.match(bw, /B&amp;W Visual Coverage Pricing/)
  assert.doesNotMatch(bw, /Colored Print Pricing/)
  assert.deepEqual(html.match(/<form[\s\S]*?<\/form>/g), before.match(/<form[\s\S]*?<\/form>/g))
  assert.equal(read(pricingPath).split('export function StandardPricingGroups')[0], baseline(pricingPath).split('export function StandardPricingGroups')[0])
})

const inventoryDeps = {
  'next/link': { default: ({ children, ...props }) => React.createElement('a', props, children) },
  'next/navigation': { useRouter: () => ({ push() {} }) },
  '@/components/ui/status-notice': { StatusNotice: notice },
  '../../app/super-admin/inventory/actions': {},
  '../../lib/inventory/unit-presentation': unit,
  './pagination-controls': { PaginationControls: () => null },
  './stat-card-styles': {}, './status-badge': { StatusBadge: () => null },
}
const inventory = load(read(inventoryPath), inventoryDeps)
const rows = Array.from({ length: 27 }, (_, n) => ({ branch_id: 'branch-' + (n % 3), branch_name: 'Branch ' + n % 3, branch_is_active: true,
  inventory_item_id: 'item-' + n, code: n === 4 ? 'lamination_unit' : 'code-' + n,
  display_name: 'ITEM_' + n + '_END', category: ['paper', 'ink_toner', 'photo_paper', 'finishing', 'tarpaulin', 'binding', 'other_existing'][n % 7],
  base_unit: 'sheet', reporting_unit: 'ream', units_per_reporting_unit: 500, quantity_on_hand: 950.125, minimum_threshold: 500,
  item_is_active: n % 4 !== 0, item_is_provisional: false, stock_status: 'in_stock', is_low_stock: false }))

test('categories use existing identities, preserve every branch row exactly and place history last', () => {
  const before = structuredClone(rows)
  const groups = inventory.groupInventoryBalances(rows)
  const flattened = groups.flatMap(group => group.items)
  assert.equal(groups.at(-1).key, 'history')
  assert.equal(flattened.length, rows.length)
  assert.equal(new Set(flattened.map(row => row.branch_id + ':' + row.inventory_item_id)).size, rows.length)
  assert.deepEqual(rows, before)
  assert.deepEqual(groups.find(group => group.key === 'history').items, rows.filter(row => !row.item_is_active))
  assert.equal(groups.find(group => group.key === 'paper').label, 'Paper & Print Media')
  assert.ok(groups.some(group => group.key === 'other_existing'))
  for (const branch of ['branch-0', 'branch-1', 'branch-2']) {
    const selected = rows.filter(row => row.branch_id === branch)
    assert.equal(inventory.groupInventoryBalances(selected).flatMap(group => group.items).length, selected.length)
  }
  const lamination = { ...rows[4], item_is_active: true }
  assert.equal(inventory.groupInventoryBalances([lamination])[0].label, 'Lamination')
})

test('rendered category pagination loses or duplicates no row; history starts collapsed', () => {
  const seen = []
  for (let page = 1; page <= 3; page++) {
    let hook = 0
    const view = load(read(inventoryPath), { ...inventoryDeps, react: { ...React,
      useState: initial => [++hook === 4 ? page : initial, () => {}], useEffect() {},
    } }).InventoryAdministration
    const workspace = { inventory: { items: rows, branches: [], selected_branch_id: null, summary: {} },
      transactions: { items: [], total_count: 0 }, reconciliation: { items: [], summary: { discrepancy_count: 0, total_checked: 27, consistent_count: 27 } } }
    const html = renderToStaticMarkup(React.createElement(view, { workspace, requestKeys: {} }))
    // The existing desktop and mobile views each render a row once per page.
    const names = [...html.matchAll(/ITEM_(\d+)_END/g)].map(match => Number(match[1]))
    assert.equal(names.length, page < 3 ? 20 : 14)
    for (const n of new Set(names)) { assert.equal(names.filter(value => value === n).length, 2); seen.push(n) }
    for (const detail of html.matchAll(/<details([^>]*)><summary[^>]*>([\s\S]*?)<\/summary>/g)) {
      assert.equal(detail[1].includes('open=""'), detail[2] !== 'Unavailable / Inactive / History')
    }
  }
  assert.equal(seen.length, rows.length)
  assert.equal(new Set(seen).size, rows.length)
})

test('only C/M/Y explanatory paragraphs disappear; Black, legacy toner and quantities match baseline', () => {
  const deps = { '../../../lib/inventory/unit-presentation': unit }
  const current = load(read(cardPath), deps).InventoryRestockCard
  const original = load(baseline(cardPath), deps).InventoryRestockCard
  for (const code of ['cyan_ink', 'magenta_ink', 'yellow_ink', 'black_ink', 'black_toner_yield', 'colored_toner_yield', 'a4_bond_paper']) {
    const item = { code, displayName: code, category: 'ink_toner', baseUnit: 'milliliter', reportingUnit: 'bottle', unitsPerReportingUnit: 65, quantityOnHand: 260, minimumThreshold: 65 }
    const before = renderToStaticMarkup(React.createElement(original, { item }))
    const after = renderToStaticMarkup(React.createElement(current, { item }))
    const expected = ['cyan_ink', 'magenta_ink', 'yellow_ink'].includes(code) ? before.replace(/<p[^>]*><strong>Provisional Estimation\.<\/strong>[\s\S]*?<\/p>/, '') : before
    assert.equal(after, expected)
  }
})

test('report change removes exactly the upper export link and its unused URL', () => {
  const path = 'app/staff/reports/page.tsx'
  const expected = baseline(path).split(/(?<=\n)/).filter(line => !line.includes('  const printUrl = ') && !line.includes('>Export PDF</Link>')).join('')
  assert.equal(read(path), expected)
  const selective = read('app/staff/reports/selective-export-control.tsx')
  assert.match(selective, /Print \/ Save as PDF/)
  assert.match(selective, /Print report categories/)
})
