import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

/**
 * Static migration safety gate only. This does NOT prove PostgreSQL permissions,
 * RLS, transfer transactions, row locks, or hosted deployment readiness.
 */
const sql = readFileSync(new URL('../../supabase/drafts/correction02_protected_transfer_provenance_REVIEW_ONLY.sql', import.meta.url), 'utf8')
const marker = /CREATE FUNCTION public\.(approve_interbranch_stock_with_packages|confirm_interbranch_package_receipt|get_interbranch_package_source_choices|get_interbranch_package_receipt)/g
const approvalSection = sql.slice(sql.indexOf('CREATE FUNCTION public.approve_interbranch_stock_with_packages('),
  sql.indexOf('CREATE FUNCTION public.confirm_interbranch_package_receipt('))

test('every dollar-quoted function definition ends its SQL statement', () => {
  for (const path of [
    '../../supabase/drafts/correction02_protected_transfer_provenance_REVIEW_ONLY.sql',
    '../../supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql',
  ]) {
    const source = readFileSync(new URL(path, import.meta.url), 'utf8')
    const definitions = [...source.matchAll(/CREATE (?:OR REPLACE )?FUNCTION\s+([\w.]+)\s*\([\s\S]*?\bAS\s*(\$[\w]*\$)[\s\S]*?\2([^\S\r\n]*;)?/g)]
    assert.ok(definitions.length >= 10, 'inspect all C02 function definitions')
    for (const definition of definitions) {
      assert.ok(definition[3], `${path}: ${definition[1]} requires a statement terminator after its closing dollar quote`)
    }
  }
})

test('proposal is isolated from production migration directory', () => {
  assert.match(sql, /DRAFT ONLY/)
  assert.match(sql, /MUST NOT be applied to hosted production/)
  assert.match(sql, /BEGIN;/)
  assert.match(sql, /COMMIT;/)
  assert.equal([...sql.matchAll(marker)].length, 4)
})

test('the legacy atomic transfer remains the authoritative stock writer', () => {
  assert.match(sql, /v_result:=public\.decide_interbranch_stock\(/)
  assert.match(sql, /IF v_result->>'status'<>'settled' THEN RETURN v_result/)
  // The migration now contains the canonical legacy writer with ONLY a
  // protected-package authorization guard; the new approval RPC itself must
  // still never mutate stock or bypass the legacy writer.
  assert.doesNotMatch(approvalSection, /UPDATE public\.branch_inventory SET/)
  assert.doesNotMatch(approvalSection, /UPDATE public\.inventory_transactions SET/)
  assert.doesNotMatch(approvalSection, /DELETE FROM public\.inventory_transactions/)
  assert.match(sql, /CREATE OR REPLACE FUNCTION public\.decide_interbranch_stock/)
  assert.match(sql, /FROM swiftpress_inventory_packages\.transfer_decision_authority a/)
  assert.match(sql, /RAISE EXCEPTION 'Verified physical-package dispatch required/)
  assert.match(sql, /DELETE FROM swiftpress_inventory_packages\.transfer_decision_authority/)
  assert.match(sql, /source packages require physical verification first/i)
})

test('only real physical source evidence is selected, and destination receipt stays separate', () => {
  assert.match(sql, /raw_source_selection jsonb NOT NULL/)
  assert.match(sql, /destination_prior_verified boolean NOT NULL/)
  assert.match(sql, /destination_scope_version bigint NOT NULL/)
  assert.match(sql, /source_scope_version bigint NOT NULL/)
  assert.match(sql, /p_expected_source_version bigint/)
  assert.match(sql, /old_src\.version IS DISTINCT FROM p_expected_source_version/)
  assert.match(sql, /p_received IS DISTINCT FROM t\.incoming_packages/)
  assert.match(sql, /public\.is_branch_admin_for\(r\.source_branch_id\)/)
  assert.match(sql, /public\.is_branch_admin_for\(t\.destination_branch_id\)/)
  assert.match(sql, /v_dest_ok:=FOUND AND old_dst\.verified/)
  assert.match(sql, /'recorded_unverified'/)
  assert.match(sql, /'awaiting_receipt'/)
})

test('retries cannot re-use a transfer identifier with different physical evidence', () => {
  assert.match(sql, /decision_operation_id uuid NOT NULL UNIQUE/)
  assert.match(sql, /received_operation_id uuid UNIQUE/)
  assert.match(sql, /previous\.raw_source_selection IS DISTINCT FROM p_selection/)
  assert.match(sql, /t\.received_packages IS DISTINCT FROM p_received/)
  assert.match(sql, /USING ERRCODE='PT409'/)
  assert.match(sql, /USING ERRCODE='23505'/)
})

test('roles are restored and the browser has no direct package manifest writes', () => {
  assert.match(sql, /ENABLE ROW LEVEL SECURITY/)
  assert.match(sql, /REVOKE ALL ON TABLE swiftpress_inventory_packages\.transfer_provenance/)
  assert.match(sql, /FROM PUBLIC,anon,authenticated,service_role/)
  assert.match(sql, /REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner/)
  assert.match(sql, /GRANT REFERENCES \(id\) ON TABLE public\.branches/)
  assert.match(sql, /REVOKE REFERENCES \(id\) ON TABLE public\.branches/)
  assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.confirm_interbranch_package_receipt/)
  assert.doesNotMatch(sql, /GRANT (?:INSERT|UPDATE|DELETE) ON TABLE swiftpress_inventory_packages\.transfer_provenance TO authenticated/)
})
