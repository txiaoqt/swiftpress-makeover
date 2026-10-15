// Execute only with separate Human authorization against a positively
// identified, disposable, fully migrated local QA database.
import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, join } from 'node:path'

const here = dirname(fileURLToPath(import.meta.url))
const source = '00000000-0000-4000-8000-000000208011'
const destination = '00000000-0000-4000-8000-000000208012'
const superAdmin = '00000000-0000-4000-8000-000000208013'
const other = '00000000-0000-4000-8000-000000208014'
const customer = '00000000-0000-4000-8000-000000208015'
const branch = '00000000-0000-4000-8000-000000208001'
const otherBranch = '00000000-0000-4000-8000-000000208003'
const item = n => `00000000-0000-4000-8000-0000002080${n}`
const transfer = n => `00000000-0000-4000-8000-0000002081${n}`
const op = n => `00000000-0000-4000-8000-0000002082${n}`
const quote = value => `'${String(value).replaceAll("'", "''")}'`
const rpc = (name, ...args) => `public.${name}(${args.map(quote).join(',')})`
const auth = process.env.SWIFTPRESS_QA_EXECUTION_AUTHORIZATION
const runId = process.env.SWIFTPRESS_QA_RUN_ID
const host = process.env.SWIFTPRESS_QA_HOST
const port = Number(process.env.SWIFTPRESS_QA_PORT)
const db = process.env.SWIFTPRESS_QA_DATABASE
const user = process.env.SWIFTPRESS_QA_USER
if (auth !== 'I_AUTHORIZE_DISPOSABLE_QA_WRITES' ||
    !/^[a-z0-9-]{12,64}$/.test(runId ?? '') ||
    host !== '127.0.0.1' ||
    !Number.isInteger(port) || port < 10000 || port > 65535 ||
    [54322, 54323, 54324].includes(port) ||
    !/^swiftpress_mr04_qa_[a-z0-9_]+$/.test(db ?? '') ||
    !/^[a-zA-Z_][a-zA-Z0-9_]*$/.test(user ?? '')) {
  throw new Error('Disposable QA identity/authorization gate failed before connection')
}
const args = ['-X', '-h', host, '-p', String(port), '-d', db, '-U', user,
  '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=verbose', '-A', '-t', '-q']
const childEnv = { ...process.env, PGCONNECT_TIMEOUT: '5', PGOPTIONS: '-c statement_timeout=15000' }
function start(extra = [], limitMs = 30000) {
  const child = spawn('psql', [...args, ...extra], { env: childEnv, stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true })
  let out = ''
  let err = ''
  child.stdout.on('data', d => { out += d.toString() })
  child.stderr.on('data', d => { err += d.toString() })
  const closed = new Promise((resolve, reject) => {
    child.once('error', reject)
    child.once('close', code => resolve({ code, get out() { return out }, get err() { return err } }))
  })
  // Attach a rejection handler now: an A session may fail while B is starting.
  closed.catch(() => {})
  let timer
  const done = Promise.race([closed, new Promise((_, reject) => {
    timer = setTimeout(() => {
      child.kill()
      reject(new Error('psql process deadline exceeded; transaction outcome unverified'))
    }, limitMs)
  })]).finally(() => clearTimeout(timer))
  done.catch(() => {})
  async function stop() {
    if (child.exitCode === null) child.kill()
    let stopTimer
    try {
      return await Promise.race([closed, new Promise((_, reject) => {
        stopTimer = setTimeout(() => reject(new Error('psql did not exit after termination')), 5000)
      })])
    } finally { clearTimeout(stopTimer) }
  }
  return { child, done, stop, output: () => out, errors: () => err }
}
async function execSql(sql, options = {}) {
  const p = start([], options.timeoutMs ?? 10000)
  let result
  try {
    p.child.stdin.end(sql + '\n')
    result = await p.done
  } catch (error) {
    const closed = await Promise.allSettled([p.stop()])
    console.error(`SQL process failed; transaction outcome unverified; process exit=${p.child.exitCode}; close=${closed[0].status}`)
    throw error
  }
  if (!options.allowError && result.code !== 0) {
    console.error(`SQL process exited ${result.code}; transaction outcome requires inspection`)
    throw new Error(`psql failed: ${result.err.trim()}`)
  }
  return result
}
async function execFile(name) {
  const p = start(['-f', join(here, name)], 20000)
  let result
  try {
    p.child.stdin.end()
    result = await p.done
  } catch (error) {
    const closed = await Promise.allSettled([p.stop()])
    console.error(`${name} process failed; transaction outcome unverified; process exit=${p.child.exitCode}; close=${closed[0].status}`)
    throw error
  }
  if (result.code !== 0) {
    console.error(`${name} exited ${result.code}; earlier fixture transactions may have committed; no cleanup attempted`)
    throw new Error(`${name} failed: ${result.err.trim()}`)
  }
  return result
}
function stateSql(actor, call) {
  return `\\set VERBOSITY verbose
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', ${quote(actor)}, true);
SELECT ${call};
COMMIT;`
}
async function call(actor, expression, expectedState = null) {
  const result = await execSql(stateSql(actor, expression), { allowError: true })
  const state = result.err.match(/ERROR:\s+([A-Z0-9]{5}):/)?.[1] ?? null
  if (expectedState === null) assert.equal(result.code, 0, result.err)
  else {
    assert.notEqual(result.code, 0, 'Expected RPC rejection')
    assert.equal(state, expectedState, result.err)
  }
  console.log(`RPC ${expression.split('(')[0]}: ${state ?? 'committed'}; response=${JSON.stringify(result.out.trim())}`)
  return result
}
async function waitOutput(proc, pattern, label, limitMs = 10000) {
  const deadline = Date.now() + limitMs
  while (Date.now() < deadline) {
    const match = proc.output().match(pattern)
    if (match) return match
    if (proc.child.exitCode !== null) throw new Error(`${label} exited before marker: ${proc.errors()}`)
    await new Promise(resolve => setTimeout(resolve, 50))
  }
  throw new Error(`${label} marker timeout`)
}
async function race(label, first, second, expectedB = null) {
  let a
  let b
  let aPid = null
  let bPid = null
  let commitIssued = false
  try {
    a = start(['-v', `actor=${first.actor}`, '-v', `call=${first.call}`])
    a.child.stdin.write(readFileSync(join(here, 'session-a.sql'), 'utf8') + '\n')
    aPid = Number((await waitOutput(a, /QA_SESSION_A_PID=(\d+)/, `${label} A`))[1])
    await waitOutput(a, /QA_SESSION_A_READY/, `${label} A ready`)
    b = start(['-v', `actor=${second.actor}`, '-v', `call=${second.call}`])
    b.child.stdin.end(readFileSync(join(here, 'session-b.sql'), 'utf8') + '\n')
    bPid = Number((await waitOutput(b, /QA_SESSION_B_PID=(\d+)/, `${label} B`))[1])
    let blocked = false
    const deadline = Date.now() + 10000
    while (Date.now() < deadline) {
      if (b.child.exitCode !== null) break
      const r = await execSql(`SET statement_timeout='3s';
        SELECT json_build_object('wait',wait_event_type,'blockers',pg_blocking_pids(pid),'query',query)
        FROM pg_stat_activity WHERE pid=${bPid};`, { timeoutMs: 4000 })
      const observation = JSON.parse(r.out.trim())
      if (observation.wait === 'Lock' && observation.blockers.includes(aPid) &&
          observation.query.includes(second.call.split('(')[0])) { blocked = true; break }
      await new Promise(resolve => setTimeout(resolve, 100))
    }
    assert.ok(blocked, `${label}: B did not wait on A's RPC lock`)
    console.log(`${label}: confirmed lock contention A=${aPid}, B=${bPid}`)
    commitIssued = true
    a.child.stdin.end('COMMIT;\n')
    const ar = await a.done
    const br = await b.done
    assert.equal(ar.code, 0, `${label} A: ${ar.err}`)
    const state = br.err.match(/ERROR:\s+([A-Z0-9]{5}):/)?.[1] ?? null
    if (expectedB === null) assert.equal(br.code, 0, `${label} B: ${br.err}`)
    else { assert.notEqual(br.code, 0); assert.equal(state, expectedB, `${label} B: ${br.err}`) }
    console.log(`${label}: A committed, response=${JSON.stringify(ar.out.trim())}; B ${expectedB ?? 'committed'}, response=${JSON.stringify(br.out.trim())}, SQLSTATE=${state ?? 'none'}`)
  } catch (error) {
    // Stop only our own sessions, then await closure. Exit alone does not
    // establish commit/rollback if the connection failed near COMMIT.
    const closures = await Promise.allSettled([a?.stop(), b?.stop()])
    const closure = (result, proc) => !proc ? 'not-started'
      : result.status === 'rejected' ? 'exit-unconfirmed'
      : `exit=${result.value?.code ?? 'unavailable'}`
    const bState = b?.errors().match(/ERROR:\s+([A-Z0-9]{5}):/)?.[1] ?? 'none'
    console.error(`${label} FAILED; A backend=${aPid ?? 'unknown'}, B backend=${bPid ?? 'unknown'}, COMMIT sent=${commitIssued}; A ${closure(closures[0], a)}, B ${closure(closures[1], b)}, B SQLSTATE=${bState}; database outcomes UNVERIFIED pending read-only inspection`)
    throw error
  }
}
const guard = await execSql(`BEGIN READ ONLY;
SELECT json_build_object(
 'name',current_database(),
 'marker',(SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database()),
 'version',current_setting('server_version_num')::integer,
 'migrations',(SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version IN
  ('20261009120000','20261010120000','20261011120000','20261011121000')),
 'active_admins',(SELECT count(*) FROM public.profiles WHERE role='super_admin'::public.user_role AND is_active),
 'fixture_conflicts',(
   (SELECT count(*) FROM public.branches WHERE id BETWEEN '00000000-0000-4000-8000-000000208001' AND '00000000-0000-4000-8000-000000208003') +
   (SELECT count(*) FROM auth.users WHERE id BETWEEN '00000000-0000-4000-8000-000000208011' AND '00000000-0000-4000-8000-000000208015') +
   (SELECT count(*) FROM public.profiles WHERE id BETWEEN '00000000-0000-4000-8000-000000208011' AND '00000000-0000-4000-8000-000000208015') +
   (SELECT count(*) FROM public.inventory_items WHERE id BETWEEN '00000000-0000-4000-8000-000000208021' AND '00000000-0000-4000-8000-000000208025') +
   (SELECT count(*) FROM public.interbranch_stock_requests WHERE id BETWEEN '00000000-0000-4000-8000-000000208101' AND '00000000-0000-4000-8000-000000208106') +
   (SELECT count(*) FROM public.interbranch_stock_events WHERE operation_id BETWEEN '00000000-0000-4000-8000-000000208111' AND '00000000-0000-4000-8000-000000208248') +
   (SELECT count(*) FROM public.inventory_transactions WHERE idempotency_key LIKE 'qa208-%' OR idempotency_key BETWEEN '00000000-0000-4000-8000-000000208201' AND '00000000-0000-4000-8000-000000208248')),
 'package',(SELECT json_build_object('unit',reporting_unit,'capacity',units_per_reporting_unit)
  FROM public.inventory_items WHERE code='lamination_unit'));
ROLLBACK;`)
const identity = JSON.parse(guard.out.trim())
assert.equal(identity.name, db)
assert.equal(identity.marker, `SWIFTPRESS_DISPOSABLE_QA:${runId}`)
assert.ok(identity.version >= 170000 && identity.version < 180000, 'PostgreSQL 17 required')
assert.equal(identity.migrations, 4, 'MR-03/MR-04 migration prerequisite missing')
assert.equal(identity.active_admins, 0, 'Unexpected active Super Admin; fixture setup refused')
assert.equal(identity.fixture_conflicts, 0, 'Fixture identifiers already exist; use a fresh disposable database')
assert.deepEqual(identity.package, { unit: 'ream', capacity: 100 },
  'Whitelisted lamination fixture prerequisite changed')
console.log('Disposable target, PostgreSQL 17, migrations, and package prerequisite verified')

await execFile('setup.sql')
console.log('Synthetic fixture setup committed')
await race('A1 concurrent restocks',
  { actor: superAdmin, call: rpc('restock_physical_inventory_unit', branch, item('21'), 'sheet', 2, op('01'), 'QA208 restock') },
  { actor: superAdmin, call: rpc('restock_physical_inventory_unit', branch, item('21'), 'sheet', 3, op('02'), 'QA208 restock') })
await call(superAdmin, rpc('restock_physical_inventory_unit', branch, item('21'), 'sheet', 2, op('01'), 'QA208 restock'))
const lamination = `(SELECT id FROM public.inventory_items WHERE code='lamination_unit')`
await race('A2 package configuration and restock',
  { actor: superAdmin, call: `public.set_super_admin_inventory_package(${lamination},'ream',101,'{"reporting_unit":"ream","capacity":100}'::jsonb)` },
  { actor: superAdmin, call: `public.restock_physical_inventory_unit('${otherBranch}',${lamination},'ream',1,'${op('03')}','QA208 package lock')` })
await call(superAdmin, `public.restock_physical_inventory_unit('${otherBranch}',${lamination},'sheet',1,'${op('04')}','QA208 stale unit')`, 'PT409')
await race('B competing dispatch',
  { actor: source, call: rpc('dispatch_interbranch_stock', transfer('01'), op('11')) },
  { actor: source, call: rpc('dispatch_interbranch_stock', transfer('02'), op('12')) }, '22003')
await race('C duplicate dispatch same ID',
  { actor: source, call: rpc('dispatch_interbranch_stock', transfer('03'), op('13')) },
  { actor: source, call: rpc('dispatch_interbranch_stock', transfer('03'), op('13')) })
await call(source, rpc('dispatch_interbranch_stock', transfer('01'), op('13')), '23505')
await call(source, rpc('dispatch_interbranch_stock', transfer('04'), op('14')))
await race('D concurrent receipt',
  { actor: destination, call: rpc('receive_interbranch_stock', transfer('04'), op('21')) },
  { actor: destination, call: rpc('receive_interbranch_stock', transfer('04'), op('22')) }, 'PT409')
await call(destination, rpc('receive_interbranch_stock', transfer('04'), op('21')))
await call(destination, rpc('receive_interbranch_stock', transfer('04'), op('23')), 'PT409')
console.log('E same-ID receipt replay and new-ID rejection verified')

// F: database replay after a committed dispatch; no network failure is created.
await call(source, rpc('dispatch_interbranch_stock', transfer('05'), op('31')))
await call(source, rpc('dispatch_interbranch_stock', transfer('05'), op('31')))
// Second database path: roll back the first dispatch, then retry with its ID.
const rolledBack = await execSql(`BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', ${quote(source)}, true);
SELECT ${rpc('dispatch_interbranch_stock', transfer('06'), op('32'))};
ROLLBACK;`)
assert.equal(rolledBack.code, 0)
await call(source, rpc('dispatch_interbranch_stock', transfer('06'), op('32')))
console.log('F database same-ID replay tested after committed and rolled-back attempts; application rejected-promise behavior is separate')

await call(other, rpc('dispatch_interbranch_stock', transfer('03'), op('41')), '42501')
await call(other, rpc('receive_interbranch_stock', transfer('03'), op('42')), '42501')
await call(other, rpc('restock_branch_inventory', item('21'), 1, op('43'), 'denied'), '42501')
await call(customer, rpc('restock_physical_inventory_unit', branch, item('21'), 'sheet', 1, op('44'), 'denied'), '42501')
await call(other, `public.settle_interbranch_stock_exception('${transfer('03')}','note',NULL,'${op('45')}','denied',NULL)`, '42501')
const directWrite = await execSql(`\\set VERBOSITY verbose
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', ${quote(other)}, true);
UPDATE public.branch_inventory SET quantity_on_hand=999 WHERE branch_id='${branch}' AND inventory_item_id='${item('21')}';
COMMIT;`, { allowError: true })
assert.notEqual(directWrite.code, 0)
assert.equal(directWrite.err.match(/ERROR:\s+([A-Z0-9]{5}):/)?.[1], '42501')
console.log('G unauthorized protected RPC attempts rejected')
await call(superAdmin, `public.settle_interbranch_stock_exception('${transfer('03')}','return',1,'${op('46')}','Verified QA return','QA208 return evidence')`)
await call(superAdmin, `public.settle_interbranch_stock_exception('${transfer('03')}','receive',1,'${op('47')}','Verified QA receipt','QA208 receipt evidence')`)
await call(superAdmin, `public.settle_interbranch_stock_exception('${transfer('03')}','writeoff',2,'${op('48')}','Verified QA loss',NULL)`)
await execFile('assertions.sql')
console.log('H stock, event, ledger, conservation, and reporting assertions passed')
