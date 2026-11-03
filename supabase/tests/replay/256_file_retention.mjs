/** Rollback-only Package 1 delta replay against an empty, isolated LOCAL schema.
 * Provision separately: container swiftpress-retention-p1-db, database
 * swiftpress_retention_p1, comment SWIFTPRESS_RETENTION_P1_DISPOSABLE.
 * No URL, hosted connection, reset, provider request, or Storage deletion.
 * node supabase/tests/replay/256_file_retention.mjs
 */
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
const container = 'swiftpress-retention-p1-db', database = 'swiftpress_retention_p1'
function sql(input) {
  const r = spawnSync('docker', ['exec', '-i', container, 'psql', '-U', 'postgres', '-d', database,
    '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { input, encoding: 'utf8', timeout: 120000, maxBuffer: 4 * 1024 * 1024 })
  if (r.error) throw r.error
  assert.equal(r.status, 0, r.stderr + '\n' + r.stdout)
  return r
}
const snapshot = `SELECT jsonb_build_object('database',current_database(),
 'marker',(SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database()),
 'orders',(SELECT count(*) FROM public.orders),'submissions',(SELECT count(*) FROM public.order_submissions),
 'profiles',(SELECT count(*) FROM public.profiles),'auth_users',(SELECT count(*) FROM auth.users),
 'storage',(SELECT count(*) FROM storage.objects),
 'retention',to_regnamespace('swiftpress_file_retention') IS NOT NULL,
 'memberships',(SELECT md5(coalesce(jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor)::text,'')) FROM pg_auth_members m));`
const before = JSON.parse(sql(snapshot).stdout.trim())
assert.equal(before.database, database)
assert.equal(before.marker, 'SWIFTPRESS_RETENTION_P1_DISPOSABLE')
assert.equal(before.retention, false, 'Requires the pre-Package-1 baseline')
for (const key of ['orders','submissions','profiles','auth_users','storage']) assert.equal(before[key], 0, `Refusing nonempty fixture: ${key}`)
const migration = readFileSync(new URL('../../migrations/20261201160000_trusted_file_retention.sql', import.meta.url), 'utf8')
const catalogSeed = readFileSync(new URL('../../migrations/20260814153000_seed_core_service_catalog.sql', import.meta.url), 'utf8')
const tests = {
  '256': '256_trusted_file_retention.test.sql',
  '239': '239_managed_receipt_versions_and_reconciliation_readiness.test.sql',
  '243': '243_exclusive_legacy_writer_boundary.test.sql',
  '257': '257_manual_absolute_expiration.test.sql',
}
const selected = process.argv[2] ?? '256'
assert.ok(Object.hasOwn(tests, selected), 'Only explicitly focused local tests are allowed')
assert.ok(process.argv.length <= 4 && (!process.argv[3] || process.argv[3] === '--baseline'), 'Invalid replay mode')
const baselineOnly = process.argv[3] === '--baseline'
const test = readFileSync(new URL(`../database/${tests[selected]}`, import.meta.url), 'utf8')
// Existing completed data must be normalized during installation, before any
// service request exists. All identities here are local rollback-only doubles.
const historicalFixture = selected === '256' && !baselineOnly ? `
SET LOCAL request.jwt.claims='{"role":"service_role"}';
INSERT INTO public.branches(id,name,address) VALUES('00000000-0000-4000-8000-000000256601','Pre-migration retention','Synthetic');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data)
 VALUES('00000000-0000-4000-8000-000000256602','authenticated','authenticated','retention-history@example.invalid','','{}','{}');
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000256602','Synthetic history','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('00000000-0000-4000-8000-000000256603','00000000-0000-4000-8000-000000256601','00000000-0000-4000-8000-000000256602','tarpaulin_printing','registered','draft');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,retention_delete_at)
 VALUES('00000000-0000-4000-8000-000000256604','00000000-0000-4000-8000-000000256603',1,'registered','history.pdf','application/pdf','pdf',7,'order-files',
 'registered/00000000-0000-4000-8000-000000256602/00000000-0000-4000-8000-000000256603/1',now()+interval '30 days');
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,total_amount,pricing_snapshot,
 service_display_name_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at)
 VALUES('00000000-0000-4000-8000-000000256605','SYNTHETIC-RETENTION-HISTORY','00000000-0000-4000-8000-000000256603','00000000-0000-4000-8000-000000256601',
 '00000000-0000-4000-8000-000000256602','tarpaulin_printing','registered','completed','tarpaulin',1,'{}','Synthetic',now()-interval '4 hours',
 now()-interval '3 hours',now()-interval '160 minutes',now()-interval '140 minutes',now()-interval '2 hours');
SET LOCAL request.jwt.claims='{}';
` : ''
const strip = (source, end) => source.replace(/^BEGIN;\s*$/m, '').replace(new RegExp(`^${end};\\s*$`, 'm'), '')
let result
try {
result = sql(`BEGIN; SET LOCAL ROLE postgres; SET LOCAL swiftpress.cp03a_isolated_tests='on';
${strip(catalogSeed, 'COMMIT')}
${historicalFixture}
${baselineOnly ? '' : strip(migration, 'COMMIT') + '\n' + strip(readFileSync(new URL('../../migrations/20261201161000_manual_absolute_deadline_authority.sql',import.meta.url),'utf8'),'COMMIT')}
${strip(test, 'ROLLBACK')}
ROLLBACK;`)
} finally {
  assert.deepEqual(JSON.parse(sql(snapshot).stdout.trim()), before, 'Replay did not restore fixture state or memberships')
}
const tap = result.stdout.split(/\r?\n/).filter(s => /^(ok \d+|not ok|1\.\.|#)/.test(s))
console.log(tap.join('\n'))
const assertions = tap.filter(s => /^ok \d+/.test(s)).length
const failures = tap.filter(s => s.startsWith('not ok')).length
console.log(JSON.stringify({ container, database, selected, baselineOnly, assertions, failures, rollbackVerified: true,
  warningCount: (result.stderr.match(/WARNING:/g) ?? []).length }))
assert.ok(tap.includes(`1..${assertions + failures}`) && assertions + failures > 0, 'Incomplete pgTAP execution')
assert.equal(failures, 0, 'Focused pgTAP assertions failed; see TAP above')
