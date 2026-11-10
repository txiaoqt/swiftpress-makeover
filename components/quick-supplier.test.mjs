import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'

const require = createRequire(import.meta.url)
const source = filename => readFileSync(new URL(filename, import.meta.url), 'utf8')
const supplierSource = source('./super-admin/supplier-procurement.tsx')
const inventorySource = source('./super-admin/inventory-administration.tsx')
const compiled = ts.transpileModule(supplierSource, {
  fileName: 'supplier-procurement.tsx',
  compilerOptions: { jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  reportDiagnostics: true,
})
const compiledModule = { exports: {} }
new Function('module', 'exports', 'require', compiled.outputText)(compiledModule, compiledModule.exports, require)
const { SupplierProcurement, QuickSupplierReplenishment } = compiledModule.exports
const branchId = '00000000-0000-4000-8000-000000000001'
const otherBranchId = '00000000-0000-4000-8000-000000000002'
const branchName = 'JCM Printing - Santa Mesa'
const shortages = [
  { branch_id: branchId, inventory_item_id: '00000000-0000-4000-8000-000000000011',
    display_name: 'A4 Bond Paper', base_unit: 'sheet', reporting_unit: 'ream' },
  { branch_id: branchId, inventory_item_id: '00000000-0000-4000-8000-000000000012',
    display_name: 'Long Bond Paper', base_unit: 'sheet', reporting_unit: 'ream' },
]
const branches = [
  { id: branchId, name: branchName, is_active: true, address: 'Test' },
  { id: otherBranchId, name: 'Other Branch', is_active: true, address: 'Test' },
]

test('supplier form and inventory TSX syntax parses cleanly', () => {
  for (const filename of ['./super-admin/supplier-procurement.tsx', './super-admin/inventory-administration.tsx']) {
    const parsed = ts.transpileModule(source(filename), {
      fileName: filename, reportDiagnostics: true,
      compilerOptions: { jsx: ts.JsxEmit.Preserve, module: ts.ModuleKind.ESNext,
        target: ts.ScriptTarget.ES2022 },
    })
    const errors = (parsed.diagnostics ?? [])
      .filter(x => x.category === ts.DiagnosticCategory.Error)
      .map(x => ts.flattenDiagnosticMessageText(x.messageText, '\n'))
    assert.deepEqual(errors, [], filename)
  }
})

test('general Contact Supplier remains an independent branch-selectable workflow', () => {
  const html = renderToStaticMarkup(React.createElement(SupplierProcurement, {
    selectedBranchId: branchId, branches,
    items: [...shortages, { branch_id: otherBranchId, inventory_item_id:
      '00000000-0000-4000-8000-000000000013',
      display_name: 'Optional Other Branch Item', base_unit: 'piece', reporting_unit: null }],
    onClose: () => {},
  }))
  assert.match(html, /Contact Supplier/)
  assert.match(html, /Items to Purchase/)
  assert.match(html, /\+ Add Item/)
  assert.match(html, /Select item/)
  assert.match(html, /Open in Gmail/)
  assert.match(html, /JCM Printing - Santa Mesa/)
  assert.match(html, /Other Branch/)
  assert.doesNotMatch(html, /Quick Replenishment/)
})

test('quick replenishment displays the immediate provided shortage list with quantity inputs', () => {
  const html = renderToStaticMarkup(React.createElement(QuickSupplierReplenishment, {
    branchName, items: shortages, onClose: () => {},
  }))
  assert.match(html, /Quick Replenishment/)
  assert.match(html, /JCM Printing - Santa Mesa/)
  assert.match(html, /A4 Bond Paper/)
  assert.match(html, /Long Bond Paper/)
  assert.equal((html.match(/placeholder="Qty"/g) ?? []).length, 2)
  assert.match(html, /Open in Gmail/)
  assert.match(html, /disabled/)
  assert.doesNotMatch(html, /Optional Other Branch Item/)
  assert.doesNotMatch(html, /\+ Add Item/)
})

test('empty quick shortlist does not offer sending an empty email', () => {
  const html = renderToStaticMarkup(React.createElement(QuickSupplierReplenishment, {
    branchName, items: [], onClose: () => {},
  }))
  assert.match(html, /No items match this stock status/)
  assert.match(html, /disabled/)
  assert.equal((html.match(/placeholder="Qty"/g) ?? []).length, 0)
})

test('both supplier workflows are draft-only, do not write inventory or send email', () => {
  assert.match(supplierSource, /https:\/\/mail\.google\.com\/mail\//)
  assert.match(supplierSource, /window\.open\(/)
  assert.doesNotMatch(supplierSource, /fetch\(|supabase\.rpc\(|mailto:|\&to=/)
  assert.match(supplierSource, /wholeQuantity\.test\(/)
  assert.match(supplierSource, /selectedIds\.size === rows\.length/)
})

test('both supplier entry points remain wired and the smaller shortcut follows balance-card scrolling', () => {
  assert.match(inventorySource, /<SupplierProcurement\b/)
  assert.match(inventorySource, /<QuickSupplierReplenishment\b/)
  assert.match(inventorySource, /stockFilter === 'low_stock' \? 'Low Stock' : 'Out of Stock'/)
  assert.match(inventorySource, /item\.branch_id === selectedBranch && item\.stock_status === stockFilter/)
  assert.match(inventorySource, /setQuickReplenishmentOpen\(false\)/)
  assert.match(inventorySource, /ref=\{balancesRef\}/)
  assert.ok(inventorySource.indexOf('<QuickSupplierReplenishment') >
    inventorySource.indexOf('ref={balancesRef}'),
  'Contextual shortcut must remain inside the Current Balances section')
  assert.doesNotMatch(inventorySource, /Clear Low Stock filter|Clear Out of Stock filter/)
  assert.match(inventorySource, /setStockFilter\(null\)/)
})
