import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'
const ts = createRequire(import.meta.url)('typescript')
const exports = {}
vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./abandoned-draft-daily-scan.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS },
}).outputText, { exports })
const good = { protocol: 1, state: 'idle', observed: 0, authorizes_deletion: false, catalog_scope: 'restricted_owner_catalog' }
for (const patch of [{ authorizes_deletion: true }, { catalog_scope: 'entire_physical_bucket' }, { protocol: 2 }, { observed: 101 }, { observed: -1 },
  { observed: 0.5 }, { observed: '1' }, { state: 'deleted' }, { state: null }]) {
  test(`reject unsafe daily response ${JSON.stringify(patch)}`, () => assert.equal(exports.parseDailyScan({ ...good, ...patch }), null))
}
test('daily coordinator resumes at most four pages without granting deletion', async () => {
  let calls = 0
  const result = await exports.observeDailyPages(async () => { calls++; return { ...good, state: 'inventory', observed: 100 } }, new AbortController().signal)
  assert.equal(calls, 4); assert.equal(result.observed, 400)
})
test('completed, disabled, busy and review states stop immediately', async () => {
  for (const state of ['idle', 'disabled', 'busy', 'review']) {
    let calls = 0
    await exports.observeDailyPages(async () => { calls++; return { ...good, state } }, new AbortController().signal)
    assert.equal(calls, 1)
  }
})
test('malformed RPC stops rather than retrying', async () => {
  let calls = 0
  await assert.rejects(exports.observeDailyPages(async () => { calls++; return null }, new AbortController().signal))
  assert.equal(calls, 1)
})
test('aborted budget dispatches no pages', async () => {
  let calls = 0; const abort = new AbortController(); abort.abort()
  await assert.rejects(exports.observeDailyPages(async () => { calls++; return good }, abort.signal))
  assert.equal(calls, 0)
})
test('SQL extends ownership/RLS, bounds keyset discovery, and preserves deletion boundary', () => {
  const sql = readFileSync(new URL('../../supabase/migrations/20261130100000_prepare_daily_managed_catalog_scan.sql', import.meta.url), 'utf8')
  assert.equal((sql.match(/FORCE ROW LEVEL SECURITY/g) || []).length, 3)
  assert.equal((sql.match(/CREATE TABLE swiftpress_abandoned_draft_discovery\./g) || []).length, 3)
  assert.doesNotMatch(sql, /CREATE TABLE swiftpress_abandoned_drafts\./)
  assert.match(sql, /next_start_at=statement_timestamp\(\)\+interval '24 hours'/)
  assert.match(sql, /FOR UPDATE SKIP LOCKED/)
  assert.match(sql, /name>s.cursor/)
  assert.match(sql, /name<=s.upper_path ORDER BY name LIMIT p_limit/)
  assert.match(sql, /s.pages>=10000/)
  assert.match(sql, /orphan_due\(w.attempt_id\)/)
  assert.match(sql, /cp03a_daily_write_path ON swiftpress_abandoned_drafts.writes\(bucket,object_path\) WHERE managed/)
  assert.match(sql, /o.version IS NULL/)
  assert.match(sql, /d.object_id IS DISTINCT FROM o.id/)
  assert.match(sql, /First discovery identity is immutable/)
  assert.match(sql, /BEFORE UPDATE OR DELETE ON swiftpress_abandoned_draft_discovery.discovered_objects/)
  assert.match(sql, /physical_absence='unverified'/)
  assert.match(sql, /'catalog_scope','restricted_owner_catalog'/)
  assert.match(sql, /REVOKE ALL ON FUNCTION public.scan_abandoned_draft_catalog/)
  assert.doesNotMatch(sql, /DELETE FROM storage|UPDATE storage|SET .*_enabled\s*=\s*true/i)
})
