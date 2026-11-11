import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const file = path => readFileSync(new URL('../../' + path, import.meta.url), 'utf8')
const actions = file('app/super-admin/inventory/actions.ts')
const ui = file('components/super-admin/inventory-administration.tsx')
const transfer = file('lib/inventory/transfer-actions.ts')
const transferUi = file('components/inventory-transfer-workspace.tsx')

test('physical-package adjustments cannot use the stock-only server action', () => {
  const start = actions.indexOf('export async function adjustSuperAdminInventoryAction(')
  const end = actions.indexOf('export async function ', start + 1)
  const source = actions.slice(start, end < 0 ? undefined : end)
  assert.match(source, /item\.logical_packages\?\.contract_version === 1/)
  assert.match(source, /item\.logical_photo_paper\?\.contract_version === 1/)
  assert.match(source, /return fail\('Physical-package inventory requires exact verified package evidence/)
  assert.ok(source.indexOf('requires exact verified package evidence') < source.indexOf("supabase.rpc('adjust_physical_inventory_unit'"),
    'server action must fail before stock-only RPC dispatch')
})

test('verified package adjustments require the protected evidence flow in the UI', () => {
  const start = ui.indexOf('function AdjustmentForm(')
  const end = ui.indexOf('function ThresholdForm(', start)
  const source = ui.slice(start, end)
  assert.match(source, /const eligiblePackages = trackedPackages && item\.logical_packages\?\.status === 'verified'/)
  assert.match(source, /eligiblePackages && <AdjustmentPackageEvidence/)
  assert.match(source, /eligiblePackages && <><input type="hidden" name="verified_packages" value="yes"/)
  assert.match(source, /disabled=\{pending \|\| blockedPackages \|\| eligiblePackages && !packageEvidenceValid\}/)
  assert.doesNotMatch(source, /packageEvidenceEnabled/)
  assert.match(source, /Use Verify Existing Packages/)
})

test('non-packaged adjustments retain their original authorized stock-only path', () => {
  assert.match(actions, /item\.unit_contract_version === 1\s*\? await supabase\.rpc\('adjust_physical_inventory_unit'/)
  assert.match(actions, /: await supabase\.rpc\('adjust_super_admin_branch_inventory'/)
})

test('transfer approval bypass remains an explicit release blocker until protected by database', () => {
  assert.match(transfer, /name = 'decide_interbranch_stock'/)
  assert.match(transferUi, /Stock-only approval or rejection/)
  // This regression deliberately documents the remaining open problem.
  // It is not a passing certification of full C02 movement coverage.
})
