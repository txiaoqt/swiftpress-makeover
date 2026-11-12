/**
 * C02 release-critical concurrency gate. Never runs on hosted Supabase.
 * Creates a NEW disposable database cloned from the independently restored
 * 2026-11-12 production logical backup. Does not modify the source restore.
 *
 * Required operator environment:
 *   SWIFTPRESS_C02_RACE_AUTH=I_AUTHORIZE_DISPOSABLE_C02_RACE_QA
 *   SWIFTPRESS_C02_RACE_RUN_ID=<lowercase-alphanumeric 8-24 chars>
 *
 * No credentials. Requires local Docker engine and restored container from
 * final-report.md. Do NOT run against original QA/production databases.
 * Deliberately leaves cloned database as evidence, never drops it.
 */
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';

const repoRoot = new URL('../../../', import.meta.url);
const candidate = new URL('supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql', repoRoot);
const test292 = new URL('supabase/tests/database/292_interbranch_package_provenance.test.sql', repoRoot);
const expectedHash = '9592acbbef246bb6a725a4dc8dc102c3b72a8faFC81aa8d217a14b5ed71d32b5'.toLowerCase();
const container = 'swiftpress-c02-production-restore-20261112-033925';
const sourceDb = 'c02_production_restore';
const candidateBytes = readFileSync(candidate);
assert.equal(createHash('sha256').update(candidateBytes).digest('hex'), expectedHash,
  'Reviewed migration SHA-256 has changed; stop');

// Validate fixture extraction BEFORE starting Docker or writing a disposable
// database. Normalize Windows CRLF so the same seed is used locally and in CI.
function extractSeed(raw) {
  const source = raw.replace(/\r\n?/g, '\n');
  const first = source.indexOf('ALTER TABLE public.profiles DISABLE TRIGGER USER;');
  const last = source.indexOf('SELECT ok((SELECT verified FROM swiftpress_inventory_packages.scopes', first);
  assert.ok(first >= 0 && last > first, 'Permanent fixture boundary changed');
  const extracted = source.slice(first, last)
    .replaceAll('000000292', '000000293')
    .replaceAll('qa292', 'qa293');
  const check = "SELECT ok(current_setting('qa293.item',true) IS NOT NULL,";
  const next = 'INSERT INTO public.branch_inventory(';
  const a = extracted.indexOf(check);
  const b = extracted.indexOf(next, a);
  assert.ok(a >= 0 && b > a && extracted.indexOf(check, a + check.length) < 0,
    'Exactly one pgTAP catalog check expected in the fixture');
  const seedSql = extracted.slice(0, a) + extracted.slice(b);
  assert.ok(!/\bSELECT\s+(ok|is|throws_ok)\s*\(/i.test(seedSql),
    'No pgTAP assertions allowed in seed');
  assert.ok(!/\bROLLBACK\b/i.test(seedSql), 'No test teardown in synthetic seed');
  assert.ok(seedSql.includes('ALTER TABLE public.profiles ENABLE TRIGGER USER;')
    && seedSql.includes("'qa293-source-opening'")
    && seedSql.includes("'qa293-destination-opening'"),
    'Mandatory fixture initialization omitted');
  return seedSql;
}
const rawTest292 = readFileSync(test292, 'utf8');
const seed = extractSeed(rawTest292);
assert.equal(extractSeed(rawTest292.replace(/\r\n?|\n/g, '\r\n')), seed,
  'Fixture extraction differs with Windows CRLF');
// This flag performs file-only preflight. It never starts Docker or connects
// to any database and requires no disposable execution authorization.
if (process.argv.includes('--verify-fixture-only')) {
  console.log('PASS C02 fixture static preflight: canonical SQL and CRLF/LF');
  process.exit(0);
}
const runId = process.env.SWIFTPRESS_C02_RACE_RUN_ID;
const auth = process.env.SWIFTPRESS_C02_RACE_AUTH;
if (auth !== 'I_AUTHORIZE_DISPOSABLE_C02_RACE_QA' ||
    !/^[a-z0-9]{8,24}$/.test(runId ?? '')) {
  throw Error('Explicit disposable C02 QA authorization and safe run ID required');
}
const db = 'swiftpress_c02_race_qa_' + runId;
const base = ['exec', '-i', container, 'psql', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1',
  '-v', 'VERBOSITY=verbose', '-U', 'postgres'];
function docker(args, input = '') {
  const r = spawnSync('docker', args, {
    input, encoding: 'utf8', maxBuffer: 4 * 1024 * 1024, timeout: 120000
  });
  if (r.error || r.status !== 0) throw Error('Local Docker step failed: ' +
    (r.error?.message ?? r.stderr?.slice(-1800) ?? 'unknown'));
  return (r.stdout ?? '').trim();
}
const mode = docker(['inspect', '-f', '{{.HostConfig.NetworkMode}}', container]);
assert.equal(mode, 'none', 'Only isolated no-network restore container allowed');
docker(['start', container]);
function query(dbName, sql) {
  return docker([...base, '-d', dbName], sql + '\n');
}
const safeSource = query(sourceDb, 'SELECT current_database() = ' + "'c02_production_restore'" +
  ' AND (SELECT count(*)=308 FROM supabase_migrations.schema_migrations)' +
  ' AND (SELECT max(version)=' + "'20261201181200'" + ' FROM supabase_migrations.schema_migrations)' +
  " AND to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NULL;");
assert.equal(safeSource, 't', 'Original restored baseline identity failed');
const exists = query(sourceDb, "SELECT EXISTS(SELECT FROM pg_database WHERE datname='" + db + "');");
assert.equal(exists, 'f', 'A prior race database exists; use a fresh run ID');
// PostgreSQL CREATE DATABASE ... TEMPLATE source requires exclusive source
// access; a legitimate other restore session caused that to fail. Instead,
// take a consistent logical read-only source snapshot and restore it into a
// fresh, empty disposable database. No connections are terminated, and the
// original restored database is never altered.
const localCloneAuthority = query(sourceDb,
  "SELECT COALESCE((SELECT rolsuper AND rolcanlogin FROM pg_roles " +
  "WHERE rolname='supabase_admin'), false);");
assert.equal(localCloneAuthority, 't',
  'Restored local Supabase administrator unavailable');
docker(['exec', container, 'createdb', '-U', 'supabase_admin',
  '-O', 'postgres', '-T', 'template0', db]);
// Both processes run inside the known no-network container. pipefail
// propagates pg_dump failures; pg_restore uses one transaction and exits on
// the first error. A failed restore leaves only the marked disposable DB.
docker(['exec', container, 'bash', '-c',
  'set -euo pipefail; pg_dump -U supabase_admin -d ' + sourceDb +
  ' --format=custom --no-password | ' +
  'pg_restore -U supabase_admin -d ' + db +
  ' --single-transaction --exit-on-error --no-password'], '');
const clonedOwner = query(db,
  "SELECT pg_get_userbyid(datdba) FROM pg_database WHERE datname=current_database();");
assert.equal(clonedOwner, 'postgres', 'Disposable clone owner differs from expected postgres');
query(db, "COMMENT ON DATABASE " + db + " IS 'SWIFTPRESS_C02_RACE_QA_DISPOSABLE:" + runId + "';");
const marker = query(db, "SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database();");
assert.equal(marker, 'SWIFTPRESS_C02_RACE_QA_DISPOSABLE:' + runId);
query(db, readFileSync(candidate, 'utf8'));
assert.equal(query(db, "SELECT to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NOT NULL;"), 't',
  'Candidate SQL must COMMIT and leave the protected provenance table installed');

// Preflight supported Realtime routing in local-only isolated clone.
const realtime = query(db, "SELECT to_regclass('realtime.messages') IS NOT NULL;");
assert.equal(realtime, 't', 'Realtime table prerequisite missing from restored clone');
docker(['exec', '-i', container, 'psql', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1',
  '-U', 'supabase_admin', '-d', db],
  "DO $x$ BEGIN IF current_user <> 'supabase_admin' OR " +
  "to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NULL " +
  "THEN RAISE EXCEPTION 'Not isolated C02 test context'; END IF; " +
  "IF NOT EXISTS (SELECT 1 FROM pg_inherits i JOIN pg_class c ON c.oid=i.inhrelid " +
  "WHERE i.inhparent='realtime.messages'::regclass AND pg_get_expr(c.relpartbound,c.oid)='DEFAULT') " +
  "THEN EXECUTE 'CREATE TABLE realtime.c02_293_fallback PARTITION OF realtime.messages DEFAULT'; " +
  "END IF; END $x$;\n");

// The fixture was statically validated before the isolated clone was made.
const src = '00000000-0000-4000-8000-000000293001';
const dst = '00000000-0000-4000-8000-000000293002';
const sourceActor = '00000000-0000-4000-8000-000000293011';
const destActor = '00000000-0000-4000-8000-000000293012';
const superActor = '00000000-0000-4000-8000-000000293013';
const t1 = '00000000-0000-4000-8000-000000293101';
const t2 = '00000000-0000-4000-8000-000000293102';
const op1 = '00000000-0000-4000-8000-000000293201';
const op2 = '00000000-0000-4000-8000-000000293202';
const failAdjustment = '00000000-0000-4000-8000-000000293301';
const failReconciliation = '00000000-0000-4000-8000-000000293302';
function authSql(actor) {
  const claims = JSON.stringify({sub: actor, role: 'authenticated'});
  return "SET LOCAL ROLE authenticated;\n" +
    "SELECT set_config('request.jwt.claim.sub','" + actor + "',true);\n" +
    "SELECT set_config('request.jwt.claims','" + claims + "',true);\n";
}
const itemSql = "(SELECT id FROM public.inventory_items WHERE code='a4_bond_paper')";
const request = (id) =>
  "SELECT public.request_interbranch_stock('" + src + "'," + itemSql +
  ",'ream',1,'" + id + "','QA293 protected race fixture');";
query(db, "BEGIN;\n" + seed + '\n' + authSql(destActor) + request(t1) + '\n' +
  request(t2) + '\nRESET ROLE;\nCOMMIT;');
function state() {
  return JSON.parse(query(db, "SELECT json_build_object(" +
    "'version',(SELECT version FROM swiftpress_inventory_packages.scopes WHERE branch_id='" + src + "' AND item_id=" + itemSql + ")," +
    "'verified',(SELECT verified FROM swiftpress_inventory_packages.scopes WHERE branch_id='" + src + "' AND item_id=" + itemSql + ")," +
    "'batch',(SELECT id FROM swiftpress_inventory_packages.batches WHERE branch_id='" + src + "' AND item_id=" + itemSql + " AND unopened>0 ORDER BY id LIMIT 1))::text;"));
}
function approve(transfer, op, batch, version) {
  return "public.approve_interbranch_stock_with_packages('" + transfer + "',1,'" + op +
    "',NULL,jsonb_build_array(jsonb_build_object('batch_id','" + batch +
    "','unopened','1','opened_base','0'))," + version + ")";
}
function adjust(version) {
  return "public.adjust_inventory_with_package_evidence('" + src + "'," + itemSql +
    ",'ream',1,'" + failAdjustment +
    "','QA293 physical race', 'decrease',1500," + version +
    ", '[{\"unit\":\"ream\",\"capacity\":500,\"count\":2,\"remaining\":500,\"unopened\":true}]'::jsonb" +
    ",'Isolated counted sealed packages after one full ream removal','" + failReconciliation + "')";
}
function session() {
  const child = spawn('docker', [...base, '-d', db], {stdio: ['pipe', 'pipe', 'pipe']});
  let stdout = '', stderr = '';
  child.stdout.on('data', d => { stdout += d.toString(); });
  child.stderr.on('data', d => { stderr += d.toString(); });
  const done = new Promise((resolve, reject) => {
    child.once('error', reject);
    child.once('close', code => resolve({code, stdout, stderr}));
  });
  done.catch(() => {});
  return {child, done, out: () => stdout, err: () => stderr};
}
async function markerWait(p, pattern) {
  for (let i=0;i<250;i++) {
    const m = p.out().match(pattern);
    if (m) return m;
    if (p.child.exitCode !== null) throw Error('Session exited before marker: ' + p.err());
    await new Promise(resolve => setTimeout(resolve, 40));
  }
  throw Error('SQL session marker deadline');
}
async function race(label, aCall, aActor, bCall, bActor) {
  const a = session();
  let b;
  try {
    a.child.stdin.write("BEGIN;\n" + authSql(aActor) +
      "SELECT 'PID_A=' || pg_backend_pid();\nSELECT " + aCall + ";\n" +
      "SELECT 'A_READY';\n");
    const aPid = Number((await markerWait(a, /PID_A=(\d+)/))[1]);
    await markerWait(a, /A_READY/);
    b = session();
    b.child.stdin.end("BEGIN;\n" + authSql(bActor) +
      "SELECT 'PID_B=' || pg_backend_pid();\nSELECT " + bCall +
      ";\nCOMMIT;\n");
    const bPid = Number((await markerWait(b, /PID_B=(\d+)/))[1]);
    let sawBlock = false;
    for (let i=0;i<150;i++) {
      const result = query(db, 'SELECT pg_blocking_pids(' + bPid + ')::text;');
      if (result.includes(String(aPid))) { sawBlock = true; break; }
      if (b.child.exitCode !== null) break;
      await new Promise(resolve => setTimeout(resolve, 40));
    }
    assert.ok(sawBlock, label + ': no real concurrent PostgreSQL lock contention detected');
    a.child.stdin.end('COMMIT;\n');
    const [ar, br] = await Promise.all([a.done, b.done]);
    assert.equal(ar.code, 0, label + ' winning transaction failed: ' + ar.stderr);
    assert.notEqual(br.code, 0, label + ' stale contender unexpectedly committed');
    assert.match(br.stderr, /PT409|22023/, label + ': unexpected losing SQLSTATE');
    console.log('PASS ' + label + ': independent connections, blocking verified, first committed, second rejected (' +
      br.stderr.match(/PT409|22023/)?.[0] + ')');
  } catch (e) {
    a.child.kill();
    b?.child.kill();
    throw e;
  }
}
const first = state();
assert.equal(first.verified, true, 'Initial physical source must be verified');
assert.ok(first.batch, 'Initial sealed batch missing');
await race('distinct transfer dispatches', approve(t1,op1,first.batch,first.version),
  sourceActor, approve(t2,op2,first.batch,first.version), sourceActor);
const afterFirst = state();
assert.equal(afterFirst.verified, true);
assert.ok(afterFirst.batch, 'Remaining real physical batch missing');
await race('transfer versus physical stock adjustment',
  approve(t2,op2,afterFirst.batch,afterFirst.version), sourceActor,
  adjust(afterFirst.version), superActor);

const result = JSON.parse(query(db, "SELECT json_build_object(" +
  "'source',(SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='" + src + "' AND inventory_item_id=" + itemSql + ")," +
  "'destination',(SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='" + dst + "' AND inventory_item_id=" + itemSql + ")," +
  "'provenance',(SELECT count(*) FROM swiftpress_inventory_packages.transfer_provenance WHERE transfer_id IN ('" + t1 + "','" + t2 + "'))," +
  "'transfer_ledger',(SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id' IN ('" + t1 + "','" + t2 + "'))," +
  "'failed_adjustment',(SELECT count(*) FROM public.inventory_transactions WHERE idempotency_key='" + failAdjustment + "')," +
  "'failed_reconciliation',(SELECT count(*) FROM swiftpress_inventory_packages.reconciliations WHERE id='" + failReconciliation + "'))::text;"));
assert.deepEqual(result, {
  source: 1000, destination: 1500, provenance: 2,
  transfer_ledger: 4, failed_adjustment: 0, failed_reconciliation: 0
});
console.log('C02 REAL CONCURRENCY GATE PASS: two independent-session conflicts; exact movement/immutability; untouched backup source; database ' + db);
