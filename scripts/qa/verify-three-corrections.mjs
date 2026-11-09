/**
 * SwiftPress: one-command, isolated three-corrections database verification.
 * From repository root: node scripts/qa/verify-three-corrections.mjs
 * Tests only. Never reinstalls migrations or contacts hosted databases.
 */
import { spawnSync } from 'node:child_process'
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { resolve, join } from 'node:path'
import { tmpdir } from 'node:os'
import { fileURLToPath } from 'node:url'

const root = resolve(fileURLToPath(new URL('../../', import.meta.url)))
const container = 'swiftpress-three-corrections-qa-20261110'
const db = 'swiftpress_three_corrections_qa'
const branch = 'module-three-approved-corrections-20261110'
const tests = [
  '278_three_controlled_corrections.test.sql',
  '240_interbranch_stock_requests_and_transfers.test.sql',
  '194_tarpaulin_integration_correction.test.sql',
]
const logDir = join(tmpdir(), 'swiftpress-three-corrections-qa-20261110')
mkdirSync(logDir, { recursive: true })

function execute(binary, args, input) {
  const r = spawnSync(binary, args, {
    cwd: root, input, encoding: 'utf8', windowsHide: true,
    maxBuffer: 16 * 1024 * 1024,
  })
  if (r.error) throw new Error(binary + ': ' + r.error.message)
  return r
}
function checked(binary, args) {
  const r = execute(binary, args)
  if (r.status !== 0) throw new Error(binary + ' failed: ' + r.stderr)
  return r.stdout.trim()
}
function preflight() {
  if (checked('git', ['branch', '--show-current']) !== branch) throw new Error('Wrong Git branch')
  if (checked('git', ['status', '--porcelain'])) throw new Error('Worktree must be clean')
  const docker = JSON.parse(checked('docker', ['inspect', container]))[0]
  if (!docker?.State?.Running || docker?.HostConfig?.NetworkMode !== 'none')
    throw new Error('Test container must be running and network-isolated')
  const q = [
    "SELECT to_regnamespace('swiftpress_transfer_batches') IS NOT NULL",
    "AND to_regprocedure('public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)') IS NOT NULL",
    "AND to_regprocedure('public.swiftpress_tarpaulin_inventory_preview(uuid)') IS NOT NULL",
    "AND (SELECT count(*) FROM pg_auth_members m WHERE m.member='postgres'::regrole",
    "AND m.grantor='postgres'::regrole AND m.roleid IN",
    "('swiftpress_transfer_owner'::regrole,'swiftpress_registered_order_owner'::regrole))=0;",
  ].join(' ')
  const state = checked('docker', [
    'exec', container, 'psql', '-X', '-U', 'postgres', '-d', db,
    '-At', '-v', 'ON_ERROR_STOP=1', '-c', q,
  ])
  if (state !== 't') throw new Error('Corrected migration or privilege cleanup missing; do not reinstall')
  // Explicitly opt in to the one additive follow-up migration in the disposable
  // offline database. Never re-run the already-installed primary migration.
  if (process.argv.includes('--install-followup')) {
    const followup = [
      "SELECT to_regprocedure('swiftpress_transfer_batches.child_id(uuid,uuid)') IS NOT NULL",
    ].join(' ')
    const already = checked('docker', [
      'exec', container, 'psql', '-X', '-U', 'postgres', '-d', db,
      '-At', '-v', 'ON_ERROR_STOP=1', '-c', followup,
    ])
    if (already !== 't') {
      const filename = join(root,'supabase','migrations',
        '20261201175100_three_corrections_private_uuid_v5_adapter.sql')
      const sql = readFileSync(filename,'utf8')
      if (!sql.includes('BEGIN;') || !sql.trimEnd().endsWith('COMMIT;'))
        throw new Error('Unreviewed additive migration transaction boundary')
      const apply = execute('docker', [
        'exec', '-i', container, 'psql', '-X', '-U', 'postgres', '-d', db,
        '-v', 'ON_ERROR_STOP=1', '-At', '-f', '-',
      ], sql)
      writeFileSync(join(logDir, 'followup-install.stdout.log'), apply.stdout ?? '')
      writeFileSync(join(logDir, 'followup-install.stderr.log'), apply.stderr ?? '')
      if (apply.status !== 0) throw new Error('Follow-up migration failed in offline Docker: '
        + (apply.stderr ?? '').split(/\r?\n/).slice(-20).join('\n'))
      console.log('PASS: Additive offline UUID adapter migration committed')
    } else console.log('PASS: Additive offline UUID adapter already installed')
  }
  // The new batch test intentionally requires its fixed-purpose UUID helper.
  if (checked('docker', [
    'exec', container, 'psql', '-X', '-U', 'postgres', '-d', db,
    '-At', '-v', 'ON_ERROR_STOP=1', '-c',
    "SELECT to_regprocedure('swiftpress_transfer_batches.child_id(uuid,uuid)') IS NOT NULL",
  ]) !== 't') throw new Error('Offline UUID follow-up not installed; rerun with --install-followup')
  console.log('PASS: Git branch and isolated installed database')
  console.log('HEAD: ' + checked('git', ['rev-parse', 'HEAD']) + '\n')
}

let failures = 0
try {
  preflight()
  for (const test of tests) {
    const source = readFileSync(join(root, 'supabase', 'tests', 'database', test), 'utf8')
    if (!/^BEGIN;\s/m.test(source) || !/^ROLLBACK;\s*$/m.test(source))
      throw new Error('Transaction/ROLLBACK guard missing in ' + test)
    // Send current repository source to psql stdin (never use a stale /tests mount).
    const r = execute('docker', [
      'exec', '-i', container, 'psql', '-X', '-U', 'postgres', '-d', db,
      '-v', 'ON_ERROR_STOP=1', '-At', '-P', 'pager=off', '-f', '-',
    ], source)
    const stdout = r.stdout ?? ''
    const stderr = r.stderr ?? ''
    writeFileSync(join(logDir, test + '.stdout.log'), stdout)
    writeFileSync(join(logDir, test + '.stderr.log'), stderr)
    const rows = stdout.split(/\r?\n/).map(x => x.trim())
    const ok = rows.filter(x => /^ok\s+\d+\b/.test(x)).length
    const errors = rows.filter(x => /^not ok\b|^Bail out!|Looks like you failed/i.test(x))
    const plan = rows.filter(x => /^1\.\.\d+$/.test(x))
    const expected = plan.length === 1 ? Number(plan[0].slice(3)) : null
    const success = r.status === 0 && errors.length === 0 && expected !== null && ok === expected
    console.log((success ? 'PASS: ' : 'FAIL: ') + test + ' (' + ok + '/'
      + (expected ?? '?') + ' assertions; exit ' + r.status + ')')
    if (!success) {
      failures++
      console.log('  Tail of stdout:\n  ' + rows.slice(-50).join('\n  '))
      if (stderr.trim()) console.log('  Tail of stderr:\n  '
        + stderr.trim().split(/\r?\n/).slice(-20).join('\n  '))
    } else if (stderr.includes('WARNING:')) {
      console.log('  PostgreSQL warnings logged separately; they did not stop the test')
    }
  }
  console.log('\nLogs: ' + logDir)
  console.log(failures ? failures + '/3 TEST SUITES FAILED' : 'ALL THREE TARGETED DATABASE SUITES PASSED')
  if (failures) process.exitCode = 1
} catch (err) {
  console.error('STOP: ' + (err instanceof Error ? err.message : String(err)))
  process.exitCode = 1
}
