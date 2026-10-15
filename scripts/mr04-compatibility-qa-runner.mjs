// Package A contains no database connection or write execution path.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { planCompatibilityPreview, validateCompatibilityManifest } from './mr04-migration-selector.mjs';

const root = resolve(fileURLToPath(new URL('..', import.meta.url)));
const manifestFile = resolve(root, 'supabase/mr04-packages/historical-compatibility/manifest.json');
const requiredSequence = ['20261011120000', '20261011121002', '20261011122001'];
const validSha = (value) => typeof value === 'string' && /^[0-9A-F]{64}$/.test(value);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
function reject(reason) { throw new Error(reason); }

export function validateAuthorization(record, plan, now = new Date()) {
  if (!record || !plan) reject('Missing authorization or plan');
  if (record.environmentClass !== 'isolated-qa' || record.lineageId !== 'mr04-historical-compatibility-qa-v1' ||
      record.target?.database !== plan.target?.database || record.target?.container !== plan.target?.container ||
      record.target?.network !== plan.target?.network || record.target?.server !== plan.target?.server ||
      String(record.target?.port) !== String(plan.target?.port)) reject('Target identity mismatch');
  if (record.postgresVersion !== '17.6' || record.postgresVersion !== plan.postgresVersion)
    reject('PostgreSQL version mismatch');
  if (!same(record.startingVersions, plan.history) || !same(record.sequence, requiredSequence) ||
      !same(record.sequence, plan.sequence)) reject('Stale starting state or sequence mismatch');
  if (!validSha(record.catalogFingerprint) || record.catalogFingerprint !== plan.catalogFingerprint)
    reject('Catalog fingerprint mismatch');
  if (!Array.isArray(record.artifacts) || record.artifacts.length !== requiredSequence.length ||
      !record.artifacts.every((entry, index) => entry.version === requiredSequence[index] &&
        entry.path === plan.artifacts?.[index]?.path && validSha(entry.sha256) &&
        entry.sha256 === plan.artifacts[index].sha256)) reject('Artifact path or checksum mismatch');
  if (!record.approvalReference || !record.backupEvidence || !record.recoveryEvidence ||
      record.scope !== 'single-isolated-qa-compatibility-replay' || record.singleUse !== true ||
      record.used !== false || !Number.isFinite(Date.parse(record.expiresAt)) ||
      Date.parse(record.expiresAt) <= now.getTime()) reject('Authorization missing, stale, or incomplete');
  return { valid: true, executable: false, reason: 'PACKAGE_B_NOT_AUTHORIZED' };
}

export function inspectManifest(manifest) {
  return validateCompatibilityManifest(manifest);
}

export function dryRun({ manifest, plan, authorization }) {
  const preview = planCompatibilityPreview({ manifest, history: plan?.history,
    baseVersions: plan?.baseVersions, names: plan?.names, targetClass: plan?.environmentClass,
    postgresVersion: plan?.postgresVersion });
  validateAuthorization(authorization, plan);
  return { ...preview, target: plan.target, reason: 'PACKAGE_B_NOT_AUTHORIZED', executable: false };
}

function main(args) {
  if (args.includes('--execute') || args.includes('--apply')) reject('PACKAGE_B_NOT_AUTHORIZED');
  const manifest = JSON.parse(readFileSync(manifestFile, 'utf8'));
  if (same(args, ['--inspect'])) {
    console.log(JSON.stringify(inspectManifest(manifest), null, 2));
    return;
  }
  if (args.length === 5 && args[0] === '--dry-run' && args[1] === '--plan-file' &&
      args[3] === '--authorization-file') {
    const plan = JSON.parse(readFileSync(resolve(args[2]), 'utf8'));
    const authorization = JSON.parse(readFileSync(resolve(args[4]), 'utf8'));
    console.log(JSON.stringify(dryRun({ manifest, plan, authorization }), null, 2));
    return;
  }
  reject('Only --inspect and authorized --dry-run are supported; database execution is unavailable');
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { main(process.argv.slice(2)); }
  catch (error) { console.error(`MR-04 QA runner blocked: ${error.message}`); process.exitCode = 1; }
}
