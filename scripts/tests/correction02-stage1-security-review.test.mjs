import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const sql = readFileSync('supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql','utf8')
const server = readFileSync('app/staff/inventory/transfers/package-actions.ts','utf8')
const view = readFileSync('components/physical-package-transfer.tsx','utf8')
const contract = readFileSync('docs/architecture/correction-02-package-provenance-acceptance.md','utf8')
const section = (start,end) => {
  const a=sql.indexOf(start),b=sql.indexOf(end,a)
  assert.ok(a>=0 && b>a,'Expected protected SQL function section exists')
  return sql.slice(a,b)
}
const approval=section('CREATE FUNCTION public.approve_interbranch_stock_with_packages(', 'CREATE FUNCTION public.confirm_interbranch_package_receipt(')
const receipt=section('CREATE FUNCTION public.confirm_interbranch_package_receipt(', 'CREATE FUNCTION public.get_interbranch_package_source_choices(')

test('approval validates actual source actor and trusted package scope before atomic legacy writer',()=>{
  assert.match(approval,/public\.is_branch_admin_for\(r\.source_branch_id\)/)
  assert.match(approval,/old_src\.verified/)
  assert.match(approval,/old_src\.version IS DISTINCT FROM p_expected_source_version/)
  assert.match(approval,/v_manifest_total IS DISTINCT FROM v_requested_base/)
  assert.match(approval,/b\.unopened</)
  assert.match(approval,/b\.active_remaining</)
  assert.match(approval,/public\.decide_interbranch_stock\(p_transfer,'approve',p_selected,p_operation,p_reason\)/)
  assert.match(approval,/now_src\.version IS DISTINCT FROM old_src\.version\+1/)
  assert.match(approval,/now_dst\.base_balance IS DISTINCT FROM v_destination_after/)
})

test('exact manifest and actor replay integrity are enforced',()=>{
  assert.match(approval,/previous\.decision_operation_id IS DISTINCT FROM p_operation/)
  assert.match(approval,/previous\.approval_actor IS DISTINCT FROM public\.current_profile_id\(\)/)
  assert.match(approval,/previous\.raw_source_selection IS DISTINCT FROM p_selection/)
  assert.match(approval,/RAISE EXCEPTION 'Transfer evidence replay differs' USING ERRCODE='23505'/)
})

test('receipt must be performed by destination actor, with exact manifest/version and no second stock writer',()=>{
  assert.match(receipt,/public\.is_branch_admin_for\(t\.destination_branch_id\)/)
  assert.match(receipt,/t\.received_actor IS DISTINCT FROM public\.current_profile_id\(\)/)
  assert.match(receipt,/p_received IS DISTINCT FROM t\.incoming_packages/)
  assert.match(receipt,/p_expected_version IS DISTINCT FROM t\.destination_scope_version/)
  assert.match(receipt,/s\.base_balance IS DISTINCT FROM t\.destination_expected_balance/)
  assert.match(receipt,/t\.destination_prior_verified/)
  assert.doesNotMatch(receipt,/UPDATE\s+public\.branch_inventory|INSERT\s+INTO\s+public\.inventory_transactions|decide_interbranch_stock\(/i)
})

test('private table and definer functions retain fixed authority; browser has only authorized RPC entry points',()=>{
  assert.match(sql,/ALTER TABLE swiftpress_inventory_packages\.transfer_provenance ENABLE ROW LEVEL SECURITY/)
  assert.match(sql,/REVOKE ALL ON TABLE swiftpress_inventory_packages\.transfer_provenance\s+FROM PUBLIC,anon,authenticated,service_role/)
  assert.match(sql,/REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner/)
  assert.match(sql,/SECURITY DEFINER SET search_path=pg_catalog/)
  assert.match(sql,/NOT has_table_privilege\('authenticated','swiftpress_inventory_packages\.transfer_provenance','SELECT'\)/)
  assert.doesNotMatch(sql,/GRANT\s+(?:INSERT|UPDATE|DELETE|ALL)\s+ON\s+TABLE\s+swiftpress_inventory_packages\.transfer_provenance\s+TO\s+(?:anon|authenticated|service_role)/i)
})

test('application refreshes protected receipt, fails closed on absent database contract and requires explicit physical attestation',()=>{
  assert.match(server,/missing\(error\.code\)/)
  assert.match(server,/requireBranchAdmin\(\)/)
  assert.match(server,/get_interbranch_package_receipt/)
  assert.match(server,/raw\.packages/)
  assert.match(server,/field\(form, 'physical_confirmation'\) !== 'yes'/)
  assert.match(view,/I physically checked that all received packages and their contents match this manifest/)
  assert.match(contract,/AT-11/)
})

test('static code inspection is NOT concurrency or live mismatch-flow proof',()=>{
  assert.ok(!/true simultaneous-writer safety proved/i.test(sql))
})
