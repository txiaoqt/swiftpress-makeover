/**
 * Test-only companion to database/249_six_corrections_combined_runtime.test.sql.
 *
 * Requires Node, Docker, psql in a LOCAL container, and an empty disposable database
 * at the production schema immediately before the three six-correction migrations.
 * Provision separately: name swiftpress_249_qa_<run>, owner postgres, database comment
 * SWIFTPRESS_TEST249_DISPOSABLE. Never use a hosted or shared business database.
 *
 * node supabase/tests/replay/249_staff_onboarding_legacy.mjs \
 *   --container LOCAL_CONTAINER --database swiftpress_249_qa_RUN
 * Optional: --user supabase_admin (default), --socket /var/run/postgresql (default).
 * There is no TCP/URL option. Credentials are never passed in arguments or printed.
 *
 * Creates its own legacy branch/identity BEFORE onboarding is installed; runs all
 * three original legacy assertions; rolls back migrations, fixtures and grants.
 * Accepted migration files are read, never edited. Only their outer BEGIN/COMMIT
 * wrappers are removed in memory to enclose the entire replay in one rollback.
 *
 * After replay, apply the three accepted migrations normally to the disposable
 * fixture, then run database/249_six_corrections_combined_runtime.test.sql with
 * psql -X -v ON_ERROR_STOP=1 or the normal pgTAP runner. That file is independently
 * rollback-safe and requires no legacy identity from this harness.
 */
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { fileURLToPath } from 'node:url'

const options = { user: 'supabase_admin', socket: '/var/run/postgresql' }
const args = process.argv.slice(2)
if (args.includes('--help')) {
  console.log('Usage: node supabase/tests/replay/249_staff_onboarding_legacy.mjs --container LOCAL_CONTAINER --database swiftpress_249_qa_RUN [--user supabase_admin] [--socket /var/run/postgresql]')
  console.log('Requires an empty pre-correction disposable DB, owner postgres, comment SWIFTPRESS_TEST249_DISPOSABLE. All replay changes roll back.')
  process.exit(0)
}
for (let index = 0; index < args.length; index += 2) {
  const key = args[index]?.replace(/^--/, '')
  assert.ok(['container', 'database', 'user', 'socket'].includes(key) && args[index + 1], 'Unknown or missing option; use --help.')
  assert.ok(args[index] === `--${key}`, 'Options must use --name value.')
  options[key] = args[index + 1]
}
assert.match(options.container ?? '', /^[A-Za-z0-9][A-Za-z0-9_.-]*$/, 'Explicit local container required.')
assert.match(options.database ?? '', /^swiftpress_249_qa_[A-Za-z0-9_]+$/, 'Disposable Test 249 database name required.')
assert.match(options.user, /^[A-Za-z_][A-Za-z0-9_]*$/)
assert.match(options.socket, /^\/[A-Za-z0-9_/-]+$/, 'Unix socket only; no network endpoint.')

const command = ['exec', '-i', options.container, 'psql', '-h', options.socket, '-U', options.user,
  '-d', options.database, '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-']
function sql(source) {
  const result = spawnSync('docker', command, { input: source, encoding: 'utf8', timeout: 120000, maxBuffer: 8 * 1024 * 1024 })
  if (result.error) throw result.error
  assert.equal(result.status, 0, result.stderr || 'Local psql failed; no replay success claimed.')
  return result
}
const snapshot = `SELECT jsonb_build_object(
 'database',current_database(),
 'marker',(SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database()),
 'profiles',(SELECT count(*) FROM public.profiles),'auth_users',(SELECT count(*) FROM auth.users),
 'branches',(SELECT count(*) FROM public.branches),'orders',(SELECT count(*) FROM public.orders),
 'payments',(SELECT count(*) FROM public.payments),'ledger',(SELECT count(*) FROM public.inventory_transactions),
 'threshold_intent',EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.branch_inventory'::regclass AND attname='threshold_intent' AND NOT attisdropped),
 'onboarding',to_regprocedure('public.swiftpress_record_staff_onboarding(uuid,uuid,uuid,uuid,text)') IS NOT NULL,
 'bottles',to_regnamespace('swiftpress_ink_bottles') IS NOT NULL,
 'memberships',(SELECT md5(coalesce(jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor)::text,'')) FROM pg_auth_members m));`
const before = JSON.parse(sql(snapshot).stdout.trim())
assert.equal(before.database, options.database)
assert.equal(before.marker, 'SWIFTPRESS_TEST249_DISPOSABLE', 'Missing explicit disposable database marker.')
for (const key of ['profiles', 'auth_users', 'branches', 'orders', 'payments', 'ledger']) assert.equal(before[key], 0, `Refusing nonempty fixture: ${key}`)
for (const key of ['threshold_intent', 'onboarding', 'bottles']) assert.equal(before[key], false, `Requires pre-correction schema: ${key}`)

const migrations = [
  '20261201120000_six_corrections_thresholds_and_staff_replacement.sql',
  '20261201121000_six_corrections_staff_onboarding.sql',
  '20261201122000_six_corrections_sequential_ink_bottles.sql',
]
const hashes = {}
function migration(name) {
  const bytes = readFileSync(new URL(`../../migrations/${name}`, import.meta.url))
  hashes[name] = createHash('sha256').update(bytes).digest('hex')
  const text = bytes.toString('utf8').replaceAll('\r\n', '\n')
  assert.equal((text.match(/^BEGIN;\s*$/gm) ?? []).length, 1, 'Unexpected migration transaction structure.')
  assert.equal((text.match(/^COMMIT;\s*$/gm) ?? []).length, 1, 'Unexpected migration transaction structure.')
  assert.match(text, /COMMIT;\s*$/)
  return `SET ROLE postgres;\n${text.replace(/^BEGIN;\s*$/m, '').replace(/COMMIT;\s*$/, '')}\nRESET ROLE;`
}
const seed = `
INSERT INTO public.branches(id,name,address,is_active)
 VALUES('00000000-0000-4000-8000-000000249900','Legacy Test 249','Synthetic replay',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000249915','authenticated','authenticated','legacy249@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
 VALUES('00000000-0000-4000-8000-000000249915','Synthetic legacy administrator','branch_admin','00000000-0000-4000-8000-000000249900',true);
`
const assertions = `
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(3);
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000249915','00000000-0000-4000-8000-000000249900',NULL,'00000000-0000-4000-8000-000000249214','login'),false,'active legacy login requires no fabricated onboarding');
RESET ROLE;
SELECT ok((SELECT is_active AND staff_onboarding IS NULL FROM public.branches WHERE id='00000000-0000-4000-8000-000000249900'),'active legacy branch remains operational and unclassified');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000249915',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000249915","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT ok(jsonb_typeof(public.get_branch_inventory())='array','legacy administrator retains authorized inventory access');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
`
const source = `BEGIN;\nSET LOCAL lock_timeout='3s';\n${migration(migrations[0])}\n${seed}\n${migration(migrations[1])}\n${migration(migrations[2])}\n${assertions}`
const result = sql(source)
const tap = result.stdout.split(/\r?\n/).filter(line => /^(?:ok \d+|not ok|1\.\.|#)/.test(line))
assert.ok(!tap.some(line => line.startsWith('not ok')), result.stdout)
assert.equal(tap.filter(line => /^ok \d+/.test(line)).length, 3, result.stdout)
assert.ok(tap.includes('1..3'), result.stdout)
const after = JSON.parse(sql(snapshot).stdout.trim())
assert.deepEqual(after, before, 'Replay did not restore its schema, fixtures or role memberships.')
for (const name of migrations) {
  assert.equal(createHash('sha256').update(readFileSync(new URL(`../../migrations/${name}`, import.meta.url))).digest('hex'), hashes[name], 'Accepted migration changed during replay.')
}
console.log(tap.join('\n'))
console.log(JSON.stringify({ legacyAssertions: '3/3', rollbackVerified: true, migrationsUnchanged: true,
  migrationHashes: hashes, backendWarningCount: (result.stderr.match(/WARNING:/g) ?? []).length,
  fixture: `${options.container}/${options.database}`, harness: fileURLToPath(import.meta.url) }))
