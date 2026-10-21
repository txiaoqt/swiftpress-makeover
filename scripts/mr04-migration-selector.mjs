// MR-04 release preview. This program never invokes Supabase db push.
// Supply the target through libpq environment variables; secrets are never printed.
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { copyFileSync, cpSync, mkdtempSync, readdirSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(fileURLToPath(new URL('..', import.meta.url)));
const canonical = join(root, 'supabase');
const packages = join(canonical, 'mr04-packages');
const enumVersion = '20261011120000';
const historicalVersion = '20261011121000';
const correctedVersion = '20261011121001';
const correctionVersion = '20261011122000';
const notificationVersion = '20261011123000';
const atomicVersion = '20261011124000';
const compatibilityId = 'mr04-historical-compatibility-qa-v1';
const compatibilityVersion = '20261011121002';
const successorVersion = '20261011122001';
const manifestPath = join(packages, 'historical-compatibility', 'manifest.json');
const originalHashes = new Map([
  [enumVersion, 'EA67E9AE6C59C4CFE8C04B50A68B945855D8A1C4739CC0BB939099A1AD913BF1'],
  [historicalVersion, 'D00EDFDA2C71B639AEC87B0B7DD25EAEEEC77B26628278684955248E605E1EE7'],
  [correctionVersion, 'DC4C809B140A53DCE4004656378FEF16EA2E2F368389034E20828C305E8690BA'],
]);

function migrationFiles(dir) {
  return readdirSync(dir).filter((name) => /^\d{14}_.+\.sql$/.test(name)).sort();
}
function versions(files) { return files.map((file) => file.slice(0, 14)); }
function equal(a, b) { return JSON.stringify(a) === JSON.stringify(b); }
// Git stores these reviewed SQL artifacts with LF; Windows worktrees may check out CRLF.
function sha256(bytes) { return createHash('sha256').update(bytes.toString('utf8').replace(/\r\n/g, '\n')).digest('hex').toUpperCase(); }
function fail(reason) { throw new Error(reason); }

export function validateCompatibilityManifest(manifest, readArtifact = (path) => readFileSync(join(root, path))) {
  if (!manifest || manifest.schemaVersion !== 1 || manifest.lineageId !== compatibilityId ||
      manifest.environment !== 'isolated-qa-only' || manifest.productionAllowed !== false ||
      manifest.postgresVersion !== '17.6' ||
      manifest.historicalRpcDefinitionMd5 !== 'c0792624261e1e2c5ca5b4afe99df8eb' ||
      manifest.packageB !== 'SOURCE_REVIEWED_NOT_AUTHORIZED_FOR_EXECUTION' ||
      manifest.databaseExecutionAuthorized !== false) fail('Compatibility manifest contract mismatch');
  if (!Array.isArray(manifest.verifiedOriginals) || manifest.verifiedOriginals.length !== 3 ||
      !Array.isArray(manifest.proposedArtifacts) || manifest.proposedArtifacts.length !== 2 ||
      !equal(manifest.sequence, [enumVersion, compatibilityVersion, successorVersion]) ||
      !equal(manifest.expectedFinalVersions, manifest.sequence) ||
      !equal(manifest.supportedStartingStates, ['fresh-isolated-qa']) ||
      !equal(manifest.conditionalStartingStates, ['historical-initial-recorded', 'failed-shared-correction-rolled-back']))
    fail('Compatibility manifest versions or states changed');
  const originals = [
    [enumVersion, '20261011120000_mr04_interbranch_transfer_contract.sql'],
    [historicalVersion, '20261011121000_mr04_interbranch_requests_and_settlement.sql'],
    [correctionVersion, '20261011122000_mr04_transfer_security_and_item_lock_correction.sql'],
  ];
  for (let i = 0; i < originals.length; i++) {
    const [version, name] = originals[i];
    const entry = manifest.verifiedOriginals[i];
    const path = `supabase/mr04-packages/historical-upgrade/migrations/${name}`;
    if (!entry || entry.version !== version || entry.path !== path ||
        entry.sha256 !== originalHashes.get(version) || sha256(readArtifact(path)) !== entry.sha256)
      fail(`Immutable checksum mismatch: ${version}`);
  }
  const proposed = [
    [compatibilityVersion, '20261011121002_mr04_historical_initial_compatibility.sql'],
    [successorVersion, '20261011122001_mr04_transfer_security_and_item_lock_successor.sql'],
  ];
  for (let i = 0; i < proposed.length; i++) {
    const [version, name] = proposed[i];
    const entry = manifest.proposedArtifacts[i];
    if (!entry || entry.version !== version ||
        entry.path !== `supabase/mr04-packages/historical-compatibility/migrations/${name}` ||
        !/^[0-9A-F]{64}$/.test(entry.sha256 ?? '') ||
        entry.status !== 'SOURCE_REVIEWED_NOT_AUTHORIZED' ||
        sha256(readArtifact(entry.path)) !== entry.sha256)
      fail(`Package B artifact contract mismatch: ${version}`);
  }
  return { lineageId: compatibilityId, executable: false, reason: 'PACKAGE_B_NOT_AUTHORIZED' };
}

export function classifyCompatibilityState(history, baseVersions, names = {}) {
  if (!Array.isArray(history) || history.some((v) => !/^\d{14}$/.test(v)) ||
      new Set(history).size !== history.length) fail('Invalid migration history');
  if (history.some((v) => /^QA_COMPAT_ONLY/i.test(names[v] ?? '')))
    fail('Diagnostic QA history is not clean provenance');
  const base = [...baseVersions].sort();
  if (new Set(base).size !== base.length || base.some((v) => v >= enumVersion))
    fail('Invalid base migration inventory');
  const seen = [...history].sort();
  if (equal(seen, base)) return { state: 'fresh-isolated-qa', classification: 'supported' };
  if (equal(seen, [...base, enumVersion, historicalVersion].sort()))
    return { state: 'historical-initial-recorded', classification: 'conditional' };
  if (equal(seen, [...base, enumVersion, compatibilityVersion].sort()))
    return { state: 'compatibility-initial-recorded', classification: 'conditional' };
  if (equal(seen, [...base, enumVersion, compatibilityVersion, successorVersion].sort()))
    return { state: 'compatibility-complete', classification: 'complete' };
  fail('Unknown or mixed MR-04 migration history');
}

export function planCompatibilityPreview({ manifest, history, baseVersions, names, targetClass, postgresVersion, readArtifact }) {
  if (targetClass !== 'isolated-qa') fail('QA compatibility lineage prohibited outside isolated QA');
  if (postgresVersion !== '17.6') fail('Unsupported PostgreSQL version');
  const integrity = validateCompatibilityManifest(manifest, readArtifact);
  const selection = classifyCompatibilityState(history, baseVersions, names);
  return { ...integrity, ...selection, selectedVersions: manifest.sequence,
    pendingVersions: manifest.sequence.filter((version) => !history.includes(version)),
    dryRun: true, databaseWrites: false };
}
function assertPackageIntegrity() {
  const enumFile = '20261011120000_mr04_interbranch_transfer_contract.sql';
  for (const lineage of ['historical-upgrade', 'corrected-initial']) {
    const bytes = readFileSync(join(packages, lineage, 'migrations', enumFile));
    if (sha256(bytes) !==
        'EA67E9AE6C59C4CFE8C04B50A68B945855D8A1C4739CC0BB939099A1AD913BF1')
      throw new Error('MR-04 enum migration bytes changed');
  }
  const historical = readFileSync(join(packages, 'historical-upgrade', 'migrations',
    '20261011121000_mr04_interbranch_requests_and_settlement.sql'));
  const checksum = sha256(historical);
  if (checksum !== 'D00EDFDA2C71B639AEC87B0B7DD25EAEEEC77B26628278684955248E605E1EE7')
    throw new Error('Historical MR-04 migration bytes changed');
  const correction = '20261011122000_mr04_transfer_security_and_item_lock_correction.sql';
  if (!readFileSync(join(packages, 'historical-upgrade', 'migrations', correction))
    .equals(readFileSync(join(packages, 'corrected-initial', 'migrations', correction))))
    throw new Error('Shared correction differs between packages');
}

export function selectLineage(history, baseVersions) {
  if (!Array.isArray(history) || history.some((v) => !/^\d{14}$/.test(v)) ||
      new Set(history).size !== history.length) throw new Error('Invalid migration history');
  const base = [...baseVersions].sort();
  const seen = [...history].sort();
  const choices = [
    ['corrected-initial', [...base]],
    ['corrected-initial', [...base, enumVersion, correctedVersion]],
    ['corrected-initial', [...base, enumVersion, correctedVersion, correctionVersion]],
    ['corrected-initial', [...base, enumVersion, correctedVersion, correctionVersion, notificationVersion]],
    ['corrected-initial', [...base, enumVersion, correctedVersion, correctionVersion, notificationVersion, atomicVersion]],
    ['historical-upgrade', [...base, enumVersion, historicalVersion]],
    ['historical-upgrade', [...base, enumVersion, historicalVersion, correctionVersion]],
  ];
  const match = choices.find(([, allowed]) => equal(seen, allowed.sort()));
  if (!match) throw new Error('Unexpected, mixed, or mismatched migration history');
  return match[0];
}

export function validatePackageFiles(baseFiles, packageFiles, lineage) {
  const base = versions(baseFiles);
  const selected = versions(packageFiles);
  const expected = lineage === 'corrected-initial'
    ? [enumVersion, correctedVersion, correctionVersion, notificationVersion, atomicVersion]
    : [enumVersion, historicalVersion, correctionVersion];
  if (!equal(selected, expected) || new Set([...base, ...selected]).size !== base.length + selected.length)
    throw new Error('Package versions or migration inventory changed');
  if (base.some((v) => v >= enumVersion)) throw new Error('Generic migration directory contains MR-04');
}

function targetHistory() {
  if (!process.env.PGDATABASE || !process.env.MR04_EXPECTED_DATABASE ||
      !process.env.MR04_EXPECTED_SERVER || !process.env.MR04_EXPECTED_PORT)
    throw new Error('Target connection and explicit database/server/port identity are required');
  const sql = `SELECT json_build_object('database',current_database(),'server',inet_server_addr()::text,'port',inet_server_port(),'postgresVersion',current_setting('server_version'),'versions',COALESCE((SELECT json_agg(version ORDER BY version) FROM supabase_migrations.schema_migrations),'[]'::json),'names',COALESCE((SELECT json_object_agg(version,name) FROM supabase_migrations.schema_migrations),'{}'::json))::text;`;
  const result = spawnSync('psql', ['-X', '-q', '-t', '-A', '-v', 'ON_ERROR_STOP=1', '-c', sql],
    { encoding: 'utf8', env: process.env });
  if (result.status !== 0) throw new Error('Read-only migration-history query failed');
  let target;
  try { target = JSON.parse(result.stdout.trim()); } catch { throw new Error('Invalid target history response'); }
  if (target.database !== process.env.MR04_EXPECTED_DATABASE ||
      target.server !== process.env.MR04_EXPECTED_SERVER ||
      String(target.port) !== process.env.MR04_EXPECTED_PORT)
    throw new Error('Target database identity mismatch');
  return target;
}

function main() {
  const args = process.argv.slice(2);
  const compatibilityPreview = equal(args, ['--preview', '--lineage', 'historical-compatibility', '--target-class', 'isolated-qa']);
  if (!equal(args, ['--preview']) && !compatibilityPreview)
    throw new Error('Only approved preview arguments are supported; this tool never pushes migrations');
  const baseFiles = migrationFiles(join(canonical, 'migrations'));
  assertPackageIntegrity();
  const target = targetHistory();
  if (target.postgresVersion !== '17.6')
    throw new Error('Unsupported PostgreSQL version');
  if (Object.values(target.names).some((name) => /^QA_COMPAT_ONLY/i.test(name ?? '')))
    throw new Error('Diagnostic QA history is not clean provenance');
  if (compatibilityPreview) {
    const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
    const plan = planCompatibilityPreview({ manifest, history: target.versions, names: target.names,
      baseVersions: versions(baseFiles), targetClass: 'isolated-qa', postgresVersion: target.postgresVersion });
    console.log(JSON.stringify({ target: { database: target.database, server: target.server, port: target.port },
      ...plan, warning: 'Preview only. Package B SQL is absent and execution is prohibited.' }, null, 2));
    return;
  }
  const lineage = selectLineage(target.versions, versions(baseFiles));
  const selectedDir = join(packages, lineage, 'migrations');
  const selectedFiles = migrationFiles(selectedDir);
  validatePackageFiles(baseFiles, selectedFiles, lineage);
  const workdir = mkdtempSync(join(tmpdir(), `swiftpress-mr04-${lineage}-`));
  copyFileSync(join(canonical, 'config.toml'), join(workdir, 'config.toml'));
  cpSync(join(canonical, 'migrations'), join(workdir, 'migrations'), { recursive: true });
  for (const file of selectedFiles) copyFileSync(join(selectedDir, file), join(workdir, 'migrations', file));
  console.log(JSON.stringify({ target: { database: target.database, server: target.server, port: target.port },
    lineage, atomicWorkflowPrepared: lineage === 'corrected-initial', selectedVersions: versions(selectedFiles),
    pendingVersions: versions(selectedFiles).filter((version) => !target.versions.includes(version)), workdir,
    dryRun: 'npx supabase db push --dry-run --workdir <selected workdir> --db-url <operator-supplied target URL>',
    warning: 'Preview only. Do not use generic supabase db push for MR-04.' }, null, 2));
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { main(); } catch (error) { console.error(`MR-04 selector blocked: ${error.message}`); process.exitCode = 1; }
}
