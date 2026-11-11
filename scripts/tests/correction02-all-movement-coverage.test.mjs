import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const file = path => readFileSync(new URL('../../' + path, import.meta.url), 'utf8')
const actions = file('app/super-admin/inventory/actions.ts')
const ui = file('components/super-admin/inventory-administration.tsx')
const transfer = file('lib/inventory/transfer-actions.ts')
const transferUi = file('components/inventory-transfer-workspace.tsx')
const branchAction = file('app/staff/inventory/transfers/actions.ts')
const migration = file('supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql')
const returnUi = file('components/physical-package-return.tsx')
const returnActions = file('app/super-admin/inventory/transfers/package-return-actions.ts')
const superTransfersPage = file('app/super-admin/inventory/transfers/page.tsx')
const liveTransfers = file('components/inventory-transfer-live.tsx')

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

test('branch approval checks protected package capability before legacy stock-only RPC', () => {
  assert.match(branchAction, /capability = await supabase\.rpc\('get_interbranch_package_source_choices'/)
  assert.match(branchAction, /typeof \(capability\.data as Record<string, unknown>\)\.package_tracked !== 'boolean'/)
  assert.match(branchAction, /package_tracked === true/)
  assert.match(branchAction, /Stock-only approval is not permitted/)
  assert.ok(branchAction.indexOf("package_tracked === true") <
    branchAction.indexOf("return submitTransfer('branch'"))
  assert.match(migration, /'package_tracked',true/)
  assert.match(migration, /'package_tracked',false/)
  assert.match(migration, /swiftpress_inventory_packages\.supports\(r\.inventory_item_id\)/)
  assert.match(migration, /swiftpress_inventory_packages\.photo_supports\(r\.inventory_item_id\)/)
})

test('direct legacy database transfer remains a release blocker until database enforcement', () => {
  assert.match(transfer, /name = 'decide_interbranch_stock'/)
  assert.match(transferUi, /Stock-only approval or rejection/)
  // Guarding the Next.js server action is necessary, NOT sufficient:
  // authenticated callers can attempt the old RPC directly.
  // The final release must enforce package requirements in PostgreSQL.
})

test('direct physical adjustment and protected transfer RPCs require private transaction-scoped evidence', () => {
  assert.match(migration, /CREATE TABLE swiftpress_inventory_packages\.adjustment_decision_authority/)
  assert.match(migration, /CREATE TABLE swiftpress_inventory_packages\.transfer_decision_authority/)
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.adjust_physical_inventory_unit/)
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.adjust_super_admin_branch_inventory/)
  assert.match(migration, /Physical-package adjustment requires actual package evidence/)
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.decide_interbranch_stock/)
  assert.match(migration, /Exact physical-package evidence required before manual adjustment/)
  assert.match(migration, /Verified physical-package dispatch required before approving stock transfer/)
  assert.match(migration, /DELETE FROM swiftpress_inventory_packages\.adjustment_decision_authority/)
  assert.match(migration, /DELETE FROM swiftpress_inventory_packages\.transfer_decision_authority/)
  assert.match(migration, /REVOKE CREATE ON SCHEMA public FROM swiftpress_inventory_finishing_owner/)
  assert.match(migration, /REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner/)
})

test('discrepancy evidence is stored without adding a second stock movement', () => {
  const start = migration.indexOf('CREATE FUNCTION public.report_interbranch_package_discrepancy(')
  const end = migration.indexOf('END $mismatch$;', start)
  assert.ok(start > -1 && end > start)
  const sql = migration.slice(start, end)
  assert.match(sql, /discrepancy_packages=p_observed/)
  assert.match(sql, /receipt_status='discrepancy_reported'/)
  assert.match(sql, /v_observed_normalized/)
  assert.doesNotMatch(sql, /UPDATE public\.branch_inventory|INSERT INTO public\.inventory_transactions/i)
})


test('physical transfer return must use the protected exact post-return reconciliation', () => {
  assert.match(migration, /CREATE TABLE swiftpress_inventory_packages\.transfer_return_authority/)
  assert.match(migration, /CREATE FUNCTION public\.settle_interbranch_package_return/)
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.settle_interbranch_stock_exception/)
  assert.match(migration, /Actual returned physical packages require verified post-return count/)
  assert.match(migration, /public\.settle_interbranch_stock_exception\(/)
  assert.match(migration, /public\.reconcile_inventory_packages\(r\.source_branch_id,r\.inventory_item_id/)
  assert.match(migration, /DELETE FROM swiftpress_inventory_packages\.transfer_return_authority/)
  assert.match(migration, /REVOKE ALL ON TABLE swiftpress_inventory_packages\.transfer_return_authority/)
})

test('Super Admin return UI is connected only to dispatched in-transit stock', () => {
  assert.match(transferUi, /role === 'super' && transfer\.status === 'dispatched' && transfer\.in_transit_base > 0/)
  assert.match(transferUi, /<PhysicalPackageReturn transferId=\{transfer\.id\}/)
  assert.match(transferUi, /operationKeys\[`\$\{transfer\.id\}:return`\]/)
  assert.match(superTransfersPage, /operationKeys=\{operationKeys\}/)
  assert.match(superTransfersPage, /transfer\.status === 'dispatched' && transfer\.in_transit_base > 0/)
  assert.match(liveTransfers, /'discrepancy', 'return'/)
  assert.match(returnUi, /loadPhysicalPackageReturn\(transferId\)/)
  assert.match(returnUi, /useActionState\(settlePhysicalPackageReturn/)
  assert.match(returnUi, /physical_confirmation/)
  assert.match(returnUi, /units4\(group\.remaining\) \* BigInt\(group\.count\)/)
  assert.match(returnUi, /Record a new complete physical count/)
  assert.match(returnActions, /settle_interbranch_package_return/)
  assert.match(returnActions, /p_reconciliation_operation: reconciliationId/)
  assert.match(returnActions, /data\.source_package_verified !== true/)
})
