import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'
const ts = createRequire(import.meta.url)('typescript')
const exports = {}
vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./abandoned-draft-reconciliation.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS },
}).outputText, { exports })
const parse = exports.parseReconciliationObservation
const empty = { protocol: 1, seeded: 0, observed: 0, present: 0, absent: 0, reappeared: 0, review: 0,
  authorizes_deletion: false, physical_absence: 'unverified' }
test('catalog absence and reappearance remain observations without deletion authority', () => {
  assert.ok(parse({ ...empty, observed: 2, present: 1, absent: 1, reappeared: 1 }))
  assert.ok(parse({ ...empty, observed: 1, review: 1 }))
  assert.ok(parse({ ...empty, observed: 1, review: 1, reappeared: 1 }))
  assert.ok(parse(empty))
})
for (const patch of [{ authorizes_deletion: true }, { physical_absence: 'proven' }, { observed: 21 },
  { observed: -1 }, { observed: NaN }, { observed: 0.5 }, { observed: '0' }, { absent: true }, { seeded: 11 },
  { reappeared: 1 }, { observed: 1 }, { protocol: 2 }, { review: null }]) {
  test(`rejects unsafe/malformed observation: ${JSON.stringify(patch)}`, () => assert.equal(parse({ ...empty, ...patch }), null))
}
for (const value of [null, [], true, 'false']) {
  test(`rejects non-object response ${JSON.stringify(value)}`, () => assert.equal(parse(value), null))
}
test('additive SQL keeps physical cleanup separate and bounds discovery/history', () => {
  const sql = readFileSync(new URL('../../supabase/migrations/20261130070000_prepare_abandoned_draft_reconciliation.sql', import.meta.url), 'utf8')
  assert.match(sql, /file_id>\$2 ORDER BY file_id LIMIT \$1/)
  assert.match(sql, /LIMIT \(p_limit\*2\) FOR UPDATE SKIP LOCKED/)
  assert.match(sql, /observations BETWEEN 0 AND 96/)
  assert.match(sql, /cleanup_due\(r.file_id\)/)
  assert.match(sql, /actual\.version::text IS DISTINCT FROM obj->>'storage_version'/)
  assert.match(sql, /last_catalog='absent' AND v_state IN \('present','identity_mismatch'\)/)
  assert.match(sql, /physical_absence='unverified'/)
  assert.match(sql, /SET search_path=pg_catalog/)
  assert.equal((sql.match(/FORCE ROW LEVEL SECURITY/g) ?? []).length, 3)
  assert.doesNotMatch(sql, /UPDATE\s+storage\.|DELETE\s+FROM\s+storage\.|CREATE POLICY.*ON storage\.|CREATE OR REPLACE FUNCTION.*finalize/i)
  assert.doesNotMatch(sql, /SET\s+(lifecycle_enabled|deletion_enabled|schedule_enabled)\s*=\s*true/i)
})

test('Test 233 preserves exact baseline and complete extension inventories plus all-table security assertions', () => {
  const sql = readFileSync(new URL('../../supabase/tests/database/233_abandoned_draft_session_preparation.test.sql', import.meta.url), 'utf8')
  const entries = [...sql.matchAll(/\('([a-z_]+)',(true|false)\)/g)]
  const baseline = entries.filter((entry) => entry[2] === 'false').map((entry) => entry[1]).sort()
  const extension = entries.filter((entry) => entry[2] === 'true').map((entry) => entry[1]).sort()
  assert.deepEqual(baseline, ['cleanup_queue', 'coordinator', 'executions', 'participants', 'sessions', 'slots', 'writes'])
  assert.deepEqual(extension, ['reconciliation', 'reconciliation_cursor', 'reconciliation_observations'])
  assert.match(sql, /WHERE NOT extension OR to_regprocedure\('public.observe_abandoned_draft_reconciliation\(integer\)'\) IS NOT NULL/)
  assert.match(sql, /bool_and\(c.relrowsecurity AND c.relforcerowsecurity\)/)
  assert.match(sql, /bool_and\(pg_get_userbyid\(c.relowner\)='swiftpress_function_owner'\)/)
  assert.match(sql, /SELECT plan\(38\)/)
})
