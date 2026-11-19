// Run from the worktree root:
// node supabase/tests/fixtures/295_photo_managed.mjs <private-qa-config.json> <new-evidence-directory>
// Config: API_URL, ANON_KEY, SERVICE_ROLE_KEY, validatorSecret, clone.
// This is an integration fixture, not a rollback-only unit fixture. Real upload
// identities/bytes and synthetic draft history are retained, never synthesized.
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { createClient } from '@supabase/supabase-js';

const [configPath, output] = process.argv.slice(2);
assert.ok(configPath && output, 'Supply private QA configuration and new evidence directory');
const cfg = JSON.parse(fs.readFileSync(configPath, 'utf8'));
assert.equal(cfg.API_URL, 'http://127.0.0.1:58521');
assert.equal(cfg.clone, 'swiftpress-integrated-photo-20261119');
const owned = spawnSync('docker', ['inspect', '--format', '{{index .Config.Labels "swiftpress.task"}}', cfg.clone], { encoding: 'utf8', windowsHide: true });
assert.equal(owned.status, 0);
assert.equal(owned.stdout.trim(), 'integrated-photo-20261119');
fs.mkdirSync(output, { recursive: true });
assert.ok(!fs.existsSync(path.join(output, '295-result.json')), 'Never overwrite an earlier run');
const logPath = path.join(output, '295-managed.log');
const report = { started: new Date().toISOString(), environment: cfg.clone, provider: '1.84.25', phases: [], complete: false };
const opts = { auth: { persistSession: false, autoRefreshToken: false } };
const admin = createClient(cfg.API_URL, cfg.SERVICE_ROLE_KEY, opts);
const api = createClient(cfg.API_URL, cfg.ANON_KEY, opts);
const good = r => { assert.equal(r.error, null, r.error?.message); return r.data; };
const db = query => {
  const r = spawnSync('docker', ['exec', '-i', cfg.clone, 'psql', '-U', 'supabase_admin', '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { input: query, encoding: 'utf8', windowsHide: true, timeout: 45000 });
  assert.equal(r.status, 0, r.stderr);
  return r.stdout.trim();
};
let psql;
try {
  const flags = JSON.parse(db("SELECT row_to_json(c) FROM (SELECT writer_model_accepted,identity_mapping_ready,writer_boundary_enabled FROM swiftpress_abandoned_drafts.coordinator WHERE singleton)c;"));
  assert.deepEqual(flags, { writer_model_accepted: true, identity_mapping_ready: true, writer_boundary_enabled: true });
  report.writerBefore = flags;
  const authLink = good(await admin.auth.admin.generateLink({ type: 'magiclink', email: 'photo-lifecycle-f35c70bf-05a0-4eba-acea-95fb209f0b15@example.invalid' }));
  const auth = good(await api.auth.verifyOtp({ token_hash: authLink.properties.hashed_token, type: 'magiclink' }));
  const owner = auth.user.id;
  const sid = good(await api.rpc('create_registered_customer_submission', { p_branch_id: 'fa622817-9bf5-4815-a9f9-1b9099b4200b', p_service_code: 'photo_print' }));
  const bytesA = fs.readFileSync('node_modules/.cache/unified-order-acceptance-20261115/authenticated-verified/synthetic-artwork.png');
  const bytesB = fs.readFileSync('node_modules/.cache/unified-order-acceptance-20261115/integrated-photo-20261119/replacement-B.png');
  const upload = async (bytes, name) => {
    const admission = good(await api.rpc('issue_registered_draft_upload', { p_submission_id: sid, p_original_file_name: name, p_mime_type: 'image/png', p_size_bytes: bytes.length }));
    const response = await fetch('http://127.0.0.1:58524/v1/draft-uploads/' + admission.attempt_id, { method: 'PUT', headers: { Authorization: 'Bearer ' + admission.ticket, 'Content-Type': 'image/png' }, body: bytes });
    assert.equal(response.status, 200, await response.clone().text());
    return admission;
  };
  const validate = async file => {
    const response = await fetch('http://127.0.0.1:58524/v1/validate', { method: 'POST', headers: { Authorization: 'Bearer ' + cfg.validatorSecret, 'Content-Type': 'application/json' }, body: JSON.stringify({ file_id: file }) });
    assert.equal(response.status, 200);
    assert.equal((await response.json()).status, 'valid');
  };
  const a = await upload(bytesA, 'test295-A.png');
  const stale = await upload(bytesB, 'test295-stale.png');
  const original = good(await api.rpc('register_managed_registered_draft_file', { p_attempt_id: a.attempt_id }));
  await validate(original);
  report.fixture = { sid, owner, original, originalAttempt: a.attempt_id, staleAttempt: stale.attempt_id, originalPath: a.path, stalePath: stale.path };
  report.phases.push({ phase: 'genuineAAndOlderPendingProviderUpload', at: new Date().toISOString() });
  const source = fs.readFileSync('supabase/tests/fixtures/295_photo_managed.sql', 'utf8');
  assert.match(fs.readFileSync('supabase/tests/database/295_photo_removal_replacement.test.sql', 'utf8'), /\\ir \.\.\/fixtures\/295_photo_managed\.sql/);
  const segments = source.split(/-- PHOTO295_PROVIDER_(?:REPLACEMENT|VALIDATION)\r?\n/);
  assert.equal(segments.length, 3);
  psql = spawn('docker', ['exec', '-i', cfg.clone, 'psql', '-U', 'supabase_admin', '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
  let stdout = '', stderr = '', ended = false;
  psql.stdout.on('data', b => { stdout += b; fs.appendFileSync(logPath, b); });
  psql.stderr.on('data', b => { stderr += b; fs.appendFileSync(logPath, b); });
  psql.on('exit', () => { ended = true; });
  const variables = values => Object.entries(values).map(([key, value]) => {
    assert.match(key, /^[a-z_]+$/);
    assert.match(String(value), /^[a-zA-Z0-9_./-]+$/);
    return `\\set ${key} '${value}'\n`;
  }).join('');
  const phase = async (sql, number) => {
    const marker = 'PHOTO295_PHASE_' + number;
    psql.stdin.write(sql + '\n\\echo ' + marker + '\n');
    const deadline = Date.now() + 90000;
    while (!stdout.includes(marker)) {
      assert.ok(!ended, stderr.slice(-1500));
      assert.ok(Date.now() < deadline, 'Bounded SQL phase deadline exceeded');
      await new Promise(resolve => setTimeout(resolve, 30));
    }
    assert.doesNotMatch(stdout, /^not ok \d+/m, stdout);
    report.phases.push({ phase: number, at: new Date().toISOString() });
  };
  await phase(variables({ sid, owner, original, original_attempt: a.attempt_id, stale_attempt: stale.attempt_id, stale_path: stale.path }) + segments[0], 1);
  const b = await upload(bytesB, 'test295-B.png');
  assert.notEqual(b.path, a.path);
  assert.notEqual(b.path, stale.path);
  report.replacement = { attempt: b.attempt_id, path: b.path };
  await phase(variables({ replacement_attempt: b.attempt_id, replacement_path: b.path }) + segments[1], 2);
  const replacement = db(`SELECT id FROM public.order_files WHERE submission_id='${sid}' AND deleted_at IS NULL;`);
  assert.match(replacement, /^[a-f0-9-]{36}$/);
  await validate(replacement);
  await phase(segments[2], 3);
  psql.stdin.end('\\q\n');
  if (!ended) await new Promise(resolve => psql.once('exit', resolve));
  assert.equal(psql.exitCode, 0, stderr);
  report.assertions = (stdout.match(/^ok \d+/gm) || []).length;
  assert.equal(report.assertions, 29);
  assert.doesNotMatch(stdout, /Looks like you/);
  report.writerAfter = JSON.parse(db("SELECT row_to_json(c) FROM (SELECT writer_model_accepted,identity_mapping_ready,writer_boundary_enabled FROM swiftpress_abandoned_drafts.coordinator WHERE singleton)c;"));
  assert.deepEqual(report.writerAfter, flags);
  report.replacement.file = replacement;
  report.complete = true;
} catch (e) {
  report.error = e.message;
  process.exitCode = 1;
} finally {
  if (psql && psql.exitCode === null) psql.stdin.end('ROLLBACK;\n\\q\n');
  report.finished = new Date().toISOString();
  fs.writeFileSync(path.join(output, '295-result.json'), JSON.stringify(report, null, 2));
  console.log(JSON.stringify({ complete: report.complete, assertions: report.assertions, error: report.error }));
}
