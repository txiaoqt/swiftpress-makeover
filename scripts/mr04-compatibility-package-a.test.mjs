import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { classifyCompatibilityState, planCompatibilityPreview, selectLineage,
  validateCompatibilityManifest, validatePackageFiles } from './mr04-migration-selector.mjs';
import { dryRun, validateAuthorization } from './mr04-compatibility-qa-runner.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const manifest = JSON.parse(readFileSync(join(root, 'supabase/mr04-packages/historical-compatibility/manifest.json')));
const base = ['20261010120000'];
const enumVersion = '20261011120000';
const historical = '20261011121000';
const compatibility = '20261011121002';
const successor = '20261011122001';
const checksum = (bytes) => createHash('sha256').update(bytes.toString('utf8').replace(/\r\n/g, '\n')).digest('hex').toUpperCase();
const readArtifact = (path) => readFileSync(join(root, path));
const preview = (overrides = {}) => planCompatibilityPreview({ manifest, history: base,
  baseVersions: base, names: {}, targetClass: 'isolated-qa', postgresVersion: '17.6',
  readArtifact, ...overrides });

test('verified originals and Package B sources match the manifest; execution remains unapproved', () => {
  assert.equal(validateCompatibilityManifest(manifest).reason, 'PACKAGE_B_NOT_AUTHORIZED');
  for (const entry of manifest.verifiedOriginals) assert.equal(checksum(readArtifact(entry.path)), entry.sha256);
  for (const entry of manifest.proposedArtifacts) assert.equal(checksum(readArtifact(entry.path)), entry.sha256);
  assert.deepEqual(manifest.proposedArtifacts.map((entry) => entry.status),
    ['SOURCE_REVIEWED_NOT_AUTHORIZED', 'SOURCE_REVIEWED_NOT_AUTHORIZED']);
  assert.equal(manifest.databaseExecutionAuthorized, false);
  assert.deepEqual(manifest.sequence, [enumVersion, compatibility, successor]);
});

test('existing selector lineage and file-inventory regressions remain', () => {
  assert.equal(selectLineage(base, base), 'corrected-initial');
  assert.equal(selectLineage([...base, enumVersion, historical], base), 'historical-upgrade');
  assert.throws(() => selectLineage([...base, enumVersion, historical, '20261011121001'], base));
  assert.equal(selectLineage([...base, enumVersion, '20261011121001', '20261011122000',
    '20261011123000'], base), 'corrected-initial');
  validatePackageFiles(['20261010120000_base.sql'], [
    '20261011120000_enum.sql', '20261011121001_corrected.sql', '20261011122000_correction.sql',
    '20261011123000_notification.sql', '20261011124000_atomic.sql',
  ], 'corrected-initial');
  validatePackageFiles(['20261010120000_base.sql'], [
    '20261011120000_enum.sql', '20261011121000_historical.sql', '20261011122000_correction.sql',
  ], 'historical-upgrade');
});

test('compatibility preview is QA-only, read-only, and labels the missing Package B gate', () => {
  const result = preview();
  assert.equal(result.state, 'fresh-isolated-qa');
  assert.equal(result.classification, 'supported');
  assert.equal(result.executable, false);
  assert.equal(result.databaseWrites, false);
  assert.equal(result.reason, 'PACKAGE_B_NOT_AUTHORIZED');
  assert.deepEqual(result.pendingVersions, [enumVersion, compatibility, successor]);
  assert.throws(() => preview({ targetClass: 'production' }), /prohibited outside isolated QA/);
  assert.throws(() => preview({ postgresVersion: '17.5' }), /Unsupported PostgreSQL version/);
});

test('unknown, mixed, duplicate, and diagnostic histories fail closed', () => {
  assert.equal(classifyCompatibilityState([...base, enumVersion, historical], base).classification, 'conditional');
  assert.throws(() => preview({ history: [...base, '20990101000000'] }), /Unknown or mixed/);
  assert.throws(() => preview({ history: [...base, enumVersion, historical, compatibility] }), /Unknown or mixed/);
  assert.throws(() => preview({ history: [...base, base[0]] }), /Invalid migration history/);
  assert.throws(() => preview({ history: [...base, enumVersion, historical],
    names: { [historical]: 'QA_COMPAT_ONLY_20261015' } }), /Diagnostic QA history/);
});

test('checksum, manifest path, and approved-hash omissions are rejected', () => {
  assert.throws(() => preview({ readArtifact: (path) => path.includes('121000') ? Buffer.from('changed') : readArtifact(path) }),
    /Immutable checksum mismatch/);
  const wrongPath = structuredClone(manifest);
  wrongPath.verifiedOriginals[0].path = '../other.sql';
  assert.throws(() => preview({ manifest: wrongPath }), /Immutable checksum mismatch/);
  const missingHash = structuredClone(manifest);
  missingHash.verifiedOriginals[0].sha256 = null;
  assert.throws(() => preview({ manifest: missingHash }), /Immutable checksum mismatch/);
  const inventedPackageBHash = structuredClone(manifest);
  inventedPackageBHash.proposedArtifacts[0].sha256 = 'A'.repeat(64);
  assert.throws(() => preview({ manifest: inventedPackageBHash }), /Package B artifact contract mismatch/);
});

const target = { database: 'qa_only', container: 'qa_db', network: 'qa_net', server: '127.0.0.1', port: 5432 };
const artifacts = manifest.sequence.map((version, index) => ({ version,
  path: index === 0 ? manifest.verifiedOriginals[0].path : manifest.proposedArtifacts[index - 1].path,
  sha256: 'A'.repeat(64) }));
const plan = { target, environmentClass: 'isolated-qa', postgresVersion: '17.6',
  history: base, baseVersions: base, names: {}, sequence: manifest.sequence,
  catalogFingerprint: 'B'.repeat(64), artifacts };
const authorization = { environmentClass: 'isolated-qa', lineageId: manifest.lineageId, target,
  postgresVersion: '17.6', startingVersions: base, sequence: manifest.sequence,
  catalogFingerprint: plan.catalogFingerprint, artifacts, approvalReference: 'TL-QA-only',
  backupEvidence: 'disposable target verified', recoveryEvidence: 'recovery procedure reviewed',
  scope: 'single-isolated-qa-compatibility-replay', singleUse: true, used: false,
  expiresAt: '2099-01-01T00:00:00.000Z' };

test('authorization binds identity, state, version, catalog, artifacts, and expiry', () => {
  assert.deepEqual(validateAuthorization(authorization, plan),
    { valid: true, executable: false, reason: 'PACKAGE_B_NOT_AUTHORIZED' });
  for (const [change, expected] of [
    [(a) => { a.target.database = 'other'; }, /Target identity/],
    [(a) => { a.postgresVersion = '17.5'; }, /PostgreSQL version/],
    [(a) => { a.startingVersions = [enumVersion]; }, /Stale starting state/],
    [(a) => { a.catalogFingerprint = 'C'.repeat(64); }, /Catalog fingerprint/],
    [(a) => { a.artifacts[1].sha256 = 'C'.repeat(64); }, /Artifact path or checksum/],
    [(a) => { a.expiresAt = '2000-01-01T00:00:00.000Z'; }, /Authorization missing/],
  ]) {
    const candidate = structuredClone(authorization);
    change(candidate);
    assert.throws(() => validateAuthorization(candidate, plan), expected);
  }
  assert.throws(() => validateAuthorization(undefined, plan), /Missing authorization/);
});

test('runner dry-run remains blocked and every write flag fails before file or database access', () => {
  const result = dryRun({ manifest, plan, authorization });
  assert.equal(result.executable, false);
  assert.equal(result.reason, 'PACKAGE_B_NOT_AUTHORIZED');
  const runner = join(root, 'scripts/mr04-compatibility-qa-runner.mjs');
  for (const args of [['--execute'], ['--apply'], ['--execute', '--plan-file', 'missing.json']]) {
    const child = spawnSync(process.execPath, [runner, ...args], { encoding: 'utf8' });
    assert.equal(child.status, 1);
    assert.match(child.stderr, /PACKAGE_B_NOT_AUTHORIZED/);
  }
  const inspect = spawnSync(process.execPath, [runner, '--inspect'], { encoding: 'utf8' });
  assert.equal(inspect.status, 0);
  assert.equal(JSON.parse(inspect.stdout).executable, false);
});
