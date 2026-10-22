import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
const read = path => readFileSync(new URL('../../' + path, import.meta.url), 'utf8').replaceAll('\r\n', '\n')
const receipt = read('supabase/migrations/20261130080000_bind_managed_storage_receipt_versions.sql')
const schedule = read('supabase/migrations/20261130090000_extend_reconciliation_schedule_readiness.sql')
const original = read('supabase/migrations/20261130040000_prepare_exclusive_draft_writers.sql')
const legacy = read('supabase/migrations/20261130060000_prepare_exact_orphan_attempt_cleanup.sql')
const qualification = read('supabase/tests/database/239_managed_receipt_versions_and_reconciliation_readiness.test.sql')
function fn(source, name) {
 const start = source.indexOf('FUNCTION ' + name + '(')
 assert.ok(start >= 0, name)
 const end = source.indexOf('END $f$;', start)
 assert.ok(end >= 0)
 return source.slice(start, end)
}
test('tuple predicate requires exact bucket/path/ID/version and rejects null/blank versions', () => {
 for (const expression of ["p_bucket='order-files'", "p_id IS NOT NULL", "p_version IS NOT NULL", "btrim(p_version)<>''",
  "p_actual_version IS NOT NULL", "btrim(p_actual_version)<>''", 'p_actual_bucket=p_bucket', 'p_actual_path=p_path', 'p_actual_id=p_id', 'p_actual_version=p_version']) assert.ok(receipt.includes(expression), expression)
 assert.match(receipt, /p_actual_version=p_version,false\)/)
})
test('receipt assertion requires accepted ledger, exact current catalog tuple and existing identity lock', () => {
 const body = fn(receipt, 'swiftpress_abandoned_drafts.assert_storage_receipt')
 for (const expression of ["writer_phase IS DISTINCT FROM 'storage_accepted'", 'w.storage_object_id IS NULL', 'w.storage_version IS NULL',
  'lock_object_references(ARRAY[w.object_path])', 'WHERE bucket_id=w.bucket AND name=w.object_path', 'o.id,o.version::text']) assert.ok(body.includes(expression), expression)
 assert.match(body, /IF NOT FOUND OR NOT swiftpress_abandoned_drafts.storage_receipt_matches/)
})
test('registration checks receipt before idempotent return and retains authoritative guards', () => {
 const body = fn(receipt, 'swiftpress_abandoned_drafts.register_upload')
 assert.ok(body.indexOf('assert_storage_receipt(p_attempt_id)') < body.indexOf('IF v.logical_file_id IS NOT NULL'))
 for (const expression of ['assert_upload_open', 'registration_blocked_at', 'generation=v.slot_generation', "writer_phase<>'storage_accepted'", 'o.version IS NULL', 'o.version::text IS DISTINCT FROM v.storage_version', 'o.metadata', 'Logical file slot already occupied']) assert.ok(body.includes(expression), expression)
})
test('preview recovery validates receipt before exposing path, using fresh volatile reads', () => {
 const body = fn(receipt, 'public.find_managed_draft_preview')
 assert.match(body, /LANGUAGE plpgsql VOLATILE SECURITY DEFINER/)
 assert.ok(body.indexOf('assert_storage_receipt(v_attempt)') < body.indexOf('RETURN v_path'))
 assert.match(body, /f.deleted_at IS NULL AND f.order_id IS NULL/)
})
test('provenance guard retains cancellation/identity defenses and rechecks original plus preview', () => {
 const body = fn(receipt, 'public.cp03a_guard_managed_file_identity')
 for (const message of ['Managed deletion blocked by unresolved writer', 'Managed file provenance is immutable', 'Managed original provenance missing', 'Managed preview provenance missing']) assert.ok(body.includes(message))
 assert.match(body, /writer IN \('registered_direct','guest_signed'\)/)
 assert.match(body, /writer='validator'.*logical_file_id=NEW.id/)
 assert.match(body, /LOOP PERFORM swiftpress_abandoned_drafts.assert_storage_receipt\(v_attempt\)/)
})
test('managed originals cannot adopt an untracked legacy preview', () => {
 const body = fn(receipt, 'public.cp03a_guard_managed_file_identity')
 assert.match(body, /NEW.preview_object_path IS NOT NULL AND EXISTS/)
 assert.match(body, /AND NOT EXISTS\(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer='validator'/)
 assert.match(body, /MESSAGE='Managed preview receipt unavailable'/)
 assert.match(receipt, /current_setting\('transaction_isolation'\)<>'read committed'/)
})
test('transaction-end recheck exists without Storage privilege expansion', () => {
 assert.match(receipt, /CREATE CONSTRAINT TRIGGER cp03a_receipt_at_transaction_end AFTER INSERT OR UPDATE ON public.order_files\s+DEFERRABLE INITIALLY DEFERRED/)
 assert.doesNotMatch(receipt, /GRANT\s+(?:UPDATE|INSERT|DELETE).*storage\.objects/i)
 assert.doesNotMatch(receipt, /(?:UPDATE|DELETE FROM|INSERT INTO)\s+storage\./i)
})
test('new helper functions are private, fixed-path restricted definers', () => {
 for (const name of ['storage_receipt_matches', 'assert_storage_receipt']) assert.match(receipt, new RegExp('CREATE FUNCTION swiftpress_abandoned_drafts\\.' + name))
 assert.match(receipt, /assert_storage_receipt\(uuid\) FROM PUBLIC,anon,authenticated,service_role/)
 assert.match(receipt, /SET LOCAL ROLE swiftpress_function_owner/)
 assert.match(receipt, /SET search_path=pg_catalog/g)
})
test('legacy schedule body is byte-equivalent after removal of the single new due predicate', () => {
 const pattern = /CREATE OR REPLACE FUNCTION public\.abandoned_draft_schedule_ready\(\)[\s\S]*?\$f\$;/
 const added = "   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.reconciliation\n    WHERE review_reason IS NULL AND next_check_at<=statement_timestamp())\n"
 assert.ok(schedule.includes(added))
 assert.equal(schedule.match(pattern)[0].replace(added, ''), legacy.match(pattern)[0])
})
test('readiness remains gated and uses the existing partial due index contract', () => {
 assert.match(schedule, /c\.schedule_enabled AND c\.lifecycle_enabled/)
 assert.match(schedule, /WHERE review_reason IS NULL AND next_check_at<=statement_timestamp\(\)/)
 const reconciliation = read('supabase/migrations/20261130070000_prepare_abandoned_draft_reconciliation.sql')
 assert.match(reconciliation, /CREATE INDEX cp03a_reconciliation_due[\s\S]*?WHERE review_reason IS NULL/)
 assert.doesNotMatch(schedule, /cron\.schedule|net\.http|UPDATE\s+swiftpress_abandoned_drafts\.coordinator/i)
})
test('both migrations restore exact owner memberships and temporary public CREATE', () => {
 for (const sql of [receipt, schedule]) {
  assert.match(sql, /WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres/)
  assert.match(sql, /REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner/)
  assert.match(sql, /REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres/)
  assert.equal((sql.match(/ EXCEPT SELECT /g) ?? []).length, 2)
  assert.match(sql, /writer_model_accepted\) THEN/)
 }
})
test('qualification has 33 assertions and cannot claim positive adoption from synthetic receipts', () => {
 assert.match(qualification, /SELECT plan\(33\)/)
 assert.equal((qualification.match(/^SELECT (?:is|ok|throws_ok)\(/gm) ?? []).length, 33)
 assert.doesNotMatch(qualification, /INSERT INTO (?:storage\.|swiftpress_abandoned_drafts\.writes)/)
 assert.match(qualification, /Predicate vectors are NOT accepted production attempts/)
 assert.match(qualification, /ROLLBACK;\s*$/)
 assert.doesNotMatch(qualification, /COMMIT;/)
})
test('new qualification covers due-only, disabled, backoff and legacy readiness', () => {
 for (const label of ['due reconciliation alone schedules', 'no work means not ready', 'disabled schedule blocks', 'disabled lifecycle blocks', 'backoff prevents unnecessary invocation', 'legacy session readiness preserved']) assert.ok(qualification.includes(label))
})
test('historical acceptance/finality implementation is not replaced by these corrections', () => {
 assert.ok(original.includes('CREATE FUNCTION swiftpress_abandoned_drafts.register_upload'))
 for (const sql of [receipt, schedule]) {
  assert.doesNotMatch(sql, /CREATE OR REPLACE FUNCTION public\.(?:observe_managed_draft_write|finalize_abandoned_draft_file_cleanup|claim_abandoned_draft_file_cleanup)/)
  assert.doesNotMatch(sql, /CREATE POLICY|ALTER POLICY|BYPASSRLS|CREATE ROLE/)
 }
})
