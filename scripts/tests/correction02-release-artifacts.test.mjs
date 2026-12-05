import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { test } from 'node:test';
import { execFileSync } from 'node:child_process';

const migration = readFileSync('supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql','utf8');
const review = readFileSync('supabase/drafts/correction02_protected_transfer_provenance_REVIEW_ONLY.sql','utf8');
const permanent = readFileSync('supabase/tests/database/292_interbranch_package_provenance.test.sql','utf8');
const fixture = readFileSync('supabase/drafts/correction02_provenance_disposable_pgtap_REVIEW_ONLY.sql','utf8');
const workflow = readFileSync('.github/workflows/verify-correction02-disposable-db.yml','utf8');
const runner = readFileSync('scripts/verify-correction02-existing-regressions.ps1','utf8');
const currentMigrations = readdirSync('supabase/migrations').filter(x=>x.endsWith('.sql'));
// This assertion describes the immutable correction02 release, not future history.
const migrations = execFileSync('git',['ls-tree','--name-only','b1fab13f0fb8b2ed6074c8693469b3b5295b39e9:supabase/migrations'],{encoding:'utf8'}).trim().split(/\r?\n/).filter(x=>x.endsWith('.sql'));
test('current additive history retains unique migration versions and the correction02 artifact',()=>{
 const versions=currentMigrations.map(x=>x.slice(0,14));
 assert.equal(new Set(versions).size,versions.length);
 assert.ok(currentMigrations.includes('20261201182000_protected_interbranch_package_provenance.sql'));
});
const body = s => {
  s = s.replace(/\r\n/g, '\n');
  const at=s.indexOf('BEGIN;\n');
  assert.ok(at>=0,'SQL must open an explicit transaction');
  return s.slice(at);
};

test('candidate SQL remains byte-exact with the UPDATED review draft; rerun changed database coverage',()=>{
  assert.equal(body(migration),body(review));
  // Equality to the current review draft is NOT proof of PostgreSQL behavior.
  // The capability flag was added after the former 33/33 fixture run.
  assert.match(migration, /'package_tracked',true/);
  assert.match(migration, /'package_tracked',false/);
  assert.match(migration,/COMMIT;\s*$/);
  assert.equal((migration.match(/\bBEGIN;/g)||[]).length,1);
  assert.equal((migration.match(/\bCOMMIT;/g)||[]).length,1);
});
test('permanent Test 292 is byte-exact with the revised rollback-only fixture; PostgreSQL proof remains pending',()=>{
  assert.equal(body(permanent),body(fixture));
  assert.match(permanent,/ROLLBACK;\s*$/);
  assert.doesNotMatch(permanent,/CREATE TABLE realtime\.qa292_messages_fallback/i);
  assert.match(permanent,/SELECT \* FROM finish\(\)/);
});
test('only one new migration version above 20261201181200',()=>{
  const versions = migrations.map(x=>x.slice(0,14));
  assert.equal(new Set(versions).size, versions.length);
  assert.equal(versions.filter(x=>x==='20261201182000').length,1);
  assert.equal(versions.filter(x=>x>'20261201182000').length,0);
  assert.equal(migrations.length,309);
});
test('CI requires the new migration and permanent test, not a second application of draft',()=>{
  assert.match(workflow,/MIGRATION_COUNT.*309/);
  assert.match(workflow,/FINAL_VERSION.*20261201182000/);
  assert.match(workflow,/for number in 250 240 278 282 283 292; do/)
  assert.match(workflow,/\$\{number\}_\*\.test\.sql/);
  assert.doesNotMatch(workflow,/Apply SQL DRAFT to ONLY/);
});
test('local guard admits only the previously proven disposable database',()=>{
  assert.match(runner,/swiftpress-three-corrections-qa-20261110/);
  assert.match(runner,/swiftpress_pkg_c02_disposable_fast1/);
  assert.doesNotMatch(runner,/\b(db reset|dropdb|TRUNCATE|supabase db push)\b/i);
  assert.match(runner,/240_interbranch_stock_requests_and_transfers/);
  assert.match(runner,/292_interbranch_package_provenance/);
  assert.doesNotMatch(runner,/250_seven_corrections_packages/);
});
