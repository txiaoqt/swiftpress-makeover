import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'
import { loadPresentation } from './helpers/load-presentation-module.mjs'
import * as units from '../lib/inventory/unit-presentation.ts'

const require = createRequire(import.meta.url)
function load(path, resolve) {
  const code = ts.transpileModule(readFileSync(path, 'utf8'), { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX,
  } }).outputText
  const loaded = { exports: {} }
  new Function('module', 'exports', 'require', code)(loaded, loaded.exports, name =>
    name === 'react' || name === 'react/jsx-runtime' || name === 'react-dom' ? require(name) : resolve(name))
  return loaded.exports
}
const ink = { code: 'black_ink', baseUnit: 'milliliter', reportingUnit: 'bottle', unitsPerReportingUnit: 65, minimumThreshold: 65, thresholdIntent: { basis: 'package', quantity: 1, selected_unit: 'bottle', current_base: 65 } }

test('thresholds use actual configured packages with accurate historical and base-only fallbacks', () => {
  assert.equal(units.inventoryThresholdPresentation({ ...ink }), '1 bottle (65 mL)')
  assert.equal(units.inventoryThresholdPresentation({ baseUnit: 'sheet', reportingUnit: 'ream', unitsPerReportingUnit: 500, minimumThreshold: 500 }), '1 ream (500 sheets)')
  assert.equal(units.inventoryThresholdPresentation({ baseUnit: 'sheet', reportingUnit: 'ream', unitsPerReportingUnit: 100, minimumThreshold: 500 }), '5 reams (500 sheets)')
  assert.equal(units.inventoryThresholdPresentation({ baseUnit: 'piece', reportingUnit: 'pack', unitsPerReportingUnit: 100, minimumThreshold: 200 }), '2 packages (200 pieces)')
  assert.equal(units.inventoryThresholdPresentation({ ...ink, minimumThreshold: 30, thresholdIntent: {basis:'base',quantity:30,selected_unit:'milliliter',current_base:30} }), '30 mL')
  assert.equal(units.inventoryThresholdPresentation({ baseUnit: 'meter', reportingUnit: null, unitsPerReportingUnit: 1, minimumThreshold: 5 }), '5 meters')
  assert.equal(units.inventoryThresholdPresentation({ ...ink, unitsPerReportingUnit: 0 }), '65 mL (threshold intent unresolved)')
})

test('bottles require durable counts and never infer unopened stock from current capacity', () => {
  for (const quantityOnHand of [195,194.5,130,129.5,65,30,.5,0,64.9999,.0001]) {
    assert.equal(units.inkBottlePresentation({...ink,quantityOnHand}),`UNRESOLVED (${units.inventoryQuantity(quantityOnHand)} mL)`)
  }
  for (const unitsPerReportingUnit of [65,100,0,-1,NaN,Infinity]) {
    assert.equal(units.inkBottlePresentation({...ink,quantityOnHand:194.5,unitsPerReportingUnit,logicalBottles:{status:'verified',version:1,unopened:1}}),'1 bottle')
  }
  for(const reportingUnit of ['pack','cartridge',null])assert.equal(units.inkBottlePresentation({...ink,quantityOnHand:30,reportingUnit}),null)
  for(const code of ['black_toner_yield','tarpaulin_ink_allowance','unrelated'])assert.equal(units.inkBottlePresentation({...ink,quantityOnHand:30,code}),null)
  assert.equal(units.inkBottlePresentation({...ink,code:'tarpaulin_cyan_ink',quantityOnHand:130,logicalBottles:{status:'verified',version:1,unopened:2}}),'2 bottles')
  assert.match(units.inventoryThresholdPresentation({...ink,thresholdIntent:undefined}),/intent unresolved/)
})

const onHand = loadPresentation('components/inventory-on-hand.tsx')
const { InventoryRestockCard } = load('app/staff/inventory/inventory-restock-card.tsx', name => name.includes('inventory-on-hand')?onHand:units)
test('positive residual ink retains stock status; display cannot change authoritative data', () => {
  const item = { ...ink, inventoryItemId: 'ink', displayName: 'Black Ink', category: 'ink_toner', quantityOnHand: 30, minimumThreshold: 10, logicalBottles: {status:'verified',version:1,unopened:0} }
  const before = structuredClone(item)
  const html = renderToStaticMarkup(React.createElement(InventoryRestockCard, { item }))
  assert.match(html, /Full bottles/)
  assert.match(html, /In Stock/)
  assert.doesNotMatch(html, /Out of Stock/)
  assert.deepEqual(item, before)
  assert.match(renderToStaticMarkup(React.createElement(InventoryRestockCard, { item: { ...item, minimumThreshold: 65, thresholdIntent: { basis: 'package', quantity: 1, selected_unit: 'bottle', current_base: 65 } } })), /Low Stock/)
})

test('Super Admin desktop and mobile balances share bottle/threshold formatting and retain supplied status', () => {
  const { InventoryAdministration } = load('components/super-admin/inventory-administration.tsx', name => {
    if (name.includes('unit-presentation')) return units
    if (name.includes('inventory-on-hand')) return onHand
    if (name.includes('package-reconciliation-form')) return {PackageReconciliationProvider:({children})=>children,PackageReconciliationForm:()=>null}
    if (name === '@/web/nav') return { useRouter: () => ({}) }
    if (name.includes('pagination-controls')) return { PaginationControls: () => null }
    if (name.includes('status-badge')) return { StatusBadge: ({ children }) => children }
    return {}
  })
  const item = { branch_id: 'branch', branch_name: 'Fixture', branch_is_active: true,
    inventory_item_id: 'ink', code: 'black_ink', display_name: 'Ink', category: 'ink_toner',
    base_unit: 'milliliter', reporting_unit: 'bottle', units_per_reporting_unit: 65,
    item_is_active: true, item_is_provisional: true, quantity_on_hand: 30, minimum_threshold: 65,
    stock_status: 'low_stock',logical_bottles:{status:'verified',version:1,unopened:0},threshold_intent:{basis:'package',quantity:1,selected_unit:'bottle',current_base:65} }
  const workspace = { inventory: { selected_branch_id: null, branches: [], items: [item],
    summary: { balance_row_count: 1, low_stock_count: 1, out_of_stock_count: 0 } },
    transactions: { items: [], total_count: 0 }, reconciliation: { summary: { discrepancy_count: 0, total_checked: 1, consistent_count: 1 } } }
  const html = renderToStaticMarkup(React.createElement(InventoryAdministration, { workspace, requestKeys: {} }))
  assert.equal(html.split('Full bottles').length - 1, 2)
  assert.equal(html.split('1 bottle (65 mL)').length - 1, 2)
  assert.match(html, /Low Stock/)
  assert.equal(item.quantity_on_hand, 30)
  assert.equal(item.stock_status, 'low_stock')
})

test('Back links use deterministic Inventory destinations for both roles', () => {
  const { InventoryTransferWorkspace } = load('components/inventory-transfer-workspace.tsx', name =>
    name === '@/web/link' ? { default: ({ children, ...props }) => React.createElement('a', props, children) } : {})
  for (const [role, href] of [['branch', '/staff/inventory'], ['super', '/super-admin/inventory']]) {
    const html = renderToStaticMarkup(React.createElement(InventoryTransferWorkspace, {
      role, transfers: [], catalog: { branches: [], items: [] }, operationKeys: {},
    }))
    assert.ok(html.includes(`href="${href}"`))
    assert.match(html, /Back to Inventory/)
  }
})

for (const role of ['staff', 'super-admin']) {
  test(`${role} layout starts independent reads concurrently and retains authorization/failure behavior`, async () => {
    const started = []
    const releases = []
    let fail = false
    const read = (name, value) => async () => {
      started.push(name)
      await new Promise(resolve => releases.push(resolve))
      if (fail && name === 'notifications') throw new Error('authorization changed during refresh')
      return value
    }
    let authChecks = 0
    let claimsChecks = 0
    const notifications = { scope: { profileId: 'profile', branchId: role === 'staff' ? 'branch' : null }, snapshot: {} }
    const { default: layout } = load(`app/${role}/layout.tsx`, name => {
      if (name.includes('shop-branding')) return { getPublicShopBranding: read('branding', { shop_name: 'SwiftPress' }) }
      if (name.includes('branch-admin-workspace')) return { getBranchAdminContext: read('context', {}) }
      if (name.includes('branch-management')) return { getBranchManagementForRender: read('context', { display_name: 'Admin' }) }
      if (name.includes('notifications/server')) return { getStaffNotificationRefresh: read('notifications', notifications) }
      if (name.includes('auth/branch-admin')) return { requireBranchAdmin: async () => {
        authChecks++
        return { branchId: 'branch', supabase: { auth: { getClaims: async () => {
          claimsChecks++; return { data: { claims: { sub: 'profile' } }, error: null }
        } } } }
      } }
      return new Proxy({}, { get: () => () => null })
    })
    const pending = layout({ children: 'protected child' })
    assert.deepEqual(started, ['branding', 'context', 'notifications'])
    releases.splice(0).forEach(resolve => resolve())
    const output = await pending
    assert.equal((role === 'staff' ? output : output.props.children).props.notifications, notifications)
    if (role === 'staff') { assert.equal(authChecks, 1); assert.equal(claimsChecks, 1) }
    started.length = 0; fail = true
    const rejected = layout({ children: 'protected child' })
    releases.splice(0).forEach(resolve => resolve())
    await assert.rejects(rejected, /authorization changed during refresh/)
  })
}
