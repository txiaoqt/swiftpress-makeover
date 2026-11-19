// Existing permanent SQL tests, unchanged, on the fully replayed task-owned DB.
import assert from 'node:assert/strict'
import { readFileSync, readdirSync, writeFileSync, mkdirSync } from 'node:fs'
import { resolve } from 'node:path'
import { spawnSync } from 'node:child_process'
import { root, evidence, container, assertOwned, docker } from './unified-order-qa.mjs'

assertOwned()
const replay = JSON.parse(readFileSync(resolve(evidence, 'dependency-replay.json')))
assert.equal(replay.passed, true, 'Never test an incomplete replay as the current application schema')
assert.equal(replay.completed.length, 309)
docker(['exec', container, 'psql', '-U', 'postgres', '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-c', 'CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;'])
// Browser attempts use uniquely named synthetic fixtures; permanent tests create their own Super Admin.
// Release only that task-owned fixture's single-active slot between phases, never an arbitrary profile.
docker(['exec', container, 'psql', '-U', 'postgres', '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-c', "DO $qa$ BEGIN IF EXISTS(SELECT 1 FROM public.profiles WHERE full_name NOT LIKE 'Synthetic QA %') THEN RAISE EXCEPTION 'Unrelated identities: refuse fixture reset'; END IF; END $qa$; UPDATE public.profiles SET is_active=false WHERE role='super_admin' AND full_name LIKE 'Synthetic QA %';"])
const selected = ['045', '047', '048', '050', '051', '059', '075', '076', '160', '164', '173', '175', '176', '193', '194', '195', '196', '205', '213', '227', '246', '257', '259', '261', '268']
const output = resolve(evidence, 'database-tests')
mkdirSync(output, { recursive: true })
const results = { environment: replay.project, evidenceType: 'Existing SQL tests with explicit synthetic fixtures; not real provider/analyzer/browser lifecycle', tests: [] }
for (const prefix of selected) {
  const files = readdirSync(resolve(root, 'supabase/tests/database')).filter(f => f.startsWith(prefix + '_') && f.endsWith('.test.sql'))
  assert.equal(files.length, 1)
  const file = files[0], bytes = readFileSync(resolve(root, 'supabase/tests/database', file))
  assert.ok(bytes.toString().includes('ROLLBACK'), 'Permanent fixture must be rollback-scoped')
  const user = /SET LOCAL SESSION AUTHORIZATION postgres/.test(bytes.toString()) ? 'supabase_admin' : 'postgres'
  const options = '-c swiftpress.cp03a_isolated_tests=on -c statement_timeout=60s -c lock_timeout=10s -c search_path=extensions,public,pg_catalog'
  const r = spawnSync('docker', ['exec', '-i', '-e', `PGOPTIONS=${options}`, '-e', 'PGAPPNAME=unified-order-permanent-tests', container, 'psql', '-U', user, '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { input: bytes, encoding: 'utf8', windowsHide: true, timeout: 120000, maxBuffer: 8 * 1024 * 1024 })
  const log = (r.stdout ?? '') + (r.stderr ?? '')
  writeFileSync(resolve(output, file + '.log'), log)
  const assertions = log.split(/\r?\n/).filter(x => /^(?:not )?ok \d+/.test(x))
  const failed = assertions.filter(x => x.startsWith('not ok'))
  const passed = r.status === 0 && assertions.length > 0 && failed.length === 0 && !/Bail out!/.test(log)
  results.tests.push({ file, user, exitCode: r.status, assertions: assertions.length, failedAssertions: failed, passed, error: r.error?.message })
  writeFileSync(resolve(output, 'results.json'), JSON.stringify(results, null, 2))
  console.log(`${prefix}: ${passed ? 'PASS' : 'FAIL'} (${assertions.length - failed.length}/${assertions.length}; exit ${r.status})`)
}
results.passed = results.tests.every(t => t.passed)
writeFileSync(resolve(output, 'results.json'), JSON.stringify(results, null, 2))
process.exitCode = results.passed ? 0 : 1
