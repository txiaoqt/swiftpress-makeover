// Local-only QA orchestration. Never imports application mutation code or accepts a hosted URL.
import assert from 'node:assert/strict'
import { createHash, randomUUID } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync, cpSync } from 'node:fs'
import { resolve, relative, basename, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'
import { spawnSync, spawn } from 'node:child_process'
import { createInterface } from 'node:readline'
import { pipeline } from 'node:stream/promises'
import ts from 'typescript'

export const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..')
export const evidence = resolve(root, 'node_modules/.cache/unified-order-acceptance-20261115')
export const project = 'swiftpress-unified-acceptance-20261115'
export const container = `supabase_db_${project}`
const workdir = resolve(evidence, 'platform')
const historicalRoot = process.env.SWIFTPRESS_HISTORICAL_EVIDENCE_ROOT
const sha = value => createHash('sha256').update(value).digest('hex')
const lf = value => value.toString('utf8').replaceAll('\r\n', '\n')
const q = value => "'" + value.replaceAll("'", "''") + "'"
const ident = value => '"' + value.replaceAll('"', '""') + '"'
const pins = {
  'mr09-drafts/release/mr09-release-manifest.v1.json': 'd49e92d685bf3ca174fe5b7e0ff63935b554b80e9d14d1e8a82cdcfa68deb5d6',
  'mr09-drafts/release/review-revisions/mr09-release-package.v4.candidate.json': 'e0cd3806553f227eedc83df4d2e1919c4ca51f66bf0c94b58b7f7dc2540a9746',
  'supabase/operations/file-retention-package1/merge-replay-result.json': '4c3497f36bc0f334dd434e6938e672842954d8d6a53c6748cb66a1883d0f2105',
}
function run(command, args, options = {}) {
  const r = spawnSync(command, args, { cwd: root, encoding: 'utf8', windowsHide: true, timeout: 120000, maxBuffer: 32 * 1024 * 1024, ...options })
  if (r.error) throw r.error
  assert.equal(r.status, 0, `${command} failed (${r.status}): ${r.stderr}\n${r.stdout}`)
  return Buffer.isBuffer(r.stdout) ? r.stdout : r.stdout.trim()
}
export function docker(args, input) { return run('docker', args, { input }) }
export function applicationSourceFingerprint() {
  const files = run('rg', ['--files', 'app', 'components', 'lib']).split(/\r?\n/).filter(path => /\.(?:tsx?|jsx?|css|json)$/.test(path))
  files.push('package-lock.json', 'package.json', 'web/build.mjs', 'web/routes.json', 'web/main.jsx', 'postcss.config.mjs', 'tsconfig.json')
  const hash = createHash('sha256')
  for (const path of files.sort()) { hash.update(path.replaceAll('\\', '/')); hash.update(readFileSync(resolve(root, path))) }
  return hash.digest('hex')
}
function jsonFile(name, value) { mkdirSync(evidence, { recursive: true }); writeFileSync(resolve(evidence, name), JSON.stringify(value, null, 2) + '\n') }
export function assertOwned() {
  const x = JSON.parse(docker(['inspect', '--format', '{{json .}}', container]))
  assert.equal(x.Name, '/' + container)
  assert.equal(x.Config.Labels['com.supabase.cli.project'], project, 'Refuse any shared or unrelated project')
  assert.equal(resolve(x.Config.Labels['com.supabase.cli.workdir']), workdir)
  // Docker Desktop can retain an empty requested HostIp while its effective published binding is loopback.
  const bindings = x.NetworkSettings.Ports ?? {}
  for (const values of Object.values(bindings)) for (const binding of values ?? []) assert.ok(['127.0.0.1', '::1'].includes(binding.HostIp), 'QA DB must bind loopback only')
}
export function openSql(user = 'postgres') {
  assertOwned()
  assert.ok(['postgres', 'supabase_admin'].includes(user))
  const child = spawn('docker', ['exec', '-i', container, 'psql', '-U', user, '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true })
  let pending = null, errorText = '', ended = false
  child.stderr.on('data', bytes => { errorText += String(bytes) })
  createInterface({ input: child.stdout }).on('line', line => {
    if (!pending) return
    if (line === pending.marker) { const task = pending; pending = null; task.resolve(task.lines.join('\n').trim()) }
    else pending.lines.push(line)
  })
  child.on('error', error => { ended = true; pending?.reject(error); pending = null })
  child.on('exit', code => { ended = true; pending?.reject(new Error(`Owned psql terminated (${code}): ${errorText}`)); pending = null })
  return {
    query(body) {
      assert.ok(!ended && !pending, 'Use one awaited query per connection; uncertain sessions cannot resume')
      return new Promise((resolve, reject) => {
        errorText = ''
        const marker = 'swiftpress_qa_' + randomUUID().replaceAll('-', '')
        pending = { marker, resolve, reject, lines: [] }
        child.stdin.write(body)
        child.stdin.write(`\nSELECT ${q(marker)};\n`)
      })
    },
    close() { child.stdin.end('\n\\q\n') },
  }
}
let connection
export function sql(body) { connection ??= openSql(); return connection.query(body) }
export function closeSql() { connection?.close(); connection = null }
export async function providerBootstrap() {
  assert.equal(await sql("SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE';"), '0')
  const provider = openSql('supabase_admin')
  try {
    // Exact provider-only installer grants from supabase/tests/replay/257_merge_platform.mjs.
    await provider.query(`GRANT USAGE ON SCHEMA realtime TO postgres WITH GRANT OPTION;
GRANT INSERT(id,payload,event,topic,private,extension),SELECT ON realtime.messages TO postgres WITH GRANT OPTION;
GRANT EXECUTE ON FUNCTION realtime.topic() TO postgres WITH GRANT OPTION;`)
  } finally { provider.close() }
  const result = JSON.parse(await sql(`SELECT jsonb_build_object('schema_usage',has_schema_privilege('postgres','realtime','USAGE WITH GRANT OPTION'),
'payload_insert',has_column_privilege('postgres','realtime.messages','payload','INSERT WITH GRANT OPTION'),
'topic_execute',has_function_privilege('postgres','realtime.topic()','EXECUTE WITH GRANT OPTION'));`))
  assert.ok(Object.values(result).every(Boolean))
  jsonFile('provider-bootstrap.json', { source: 'supabase/tests/replay/257_merge_platform.mjs', applicationObjectsCreated: false, dataCopied: false, ...result })
}
function roleContracts() {
  const source = readFileSync(resolve(root, 'supabase/tests/replay/257_merge_replay.mjs'), 'utf8')
  const ast = ts.createSourceFile('replay.mjs', source, ts.ScriptTarget.Latest, true, ts.ScriptKind.JS)
  let value
  function visit(node) {
    if (ts.isVariableDeclaration(node) && node.name.getText(ast) === 'membershipContracts') value = JSON.parse(node.initializer.getText(ast))
    ts.forEachChild(node, visit)
  }
  visit(ast)
  assert.ok(value)
  return value
}

export function buildReplayPlan(sourceRoot = root, historyRoot = historicalRoot) {
  assert.ok(historyRoot, 'Provide the genuine external SWIFTPRESS_HISTORICAL_EVIDENCE_ROOT')
  const artifacts = Object.fromEntries(Object.entries(pins).map(([path, expected]) => {
    const bytes = readFileSync(resolve(historyRoot, path))
    assert.equal(sha(bytes), expected, 'Historical evidence hash: ' + path)
    return [path, JSON.parse(bytes)]
  }))
  const old = artifacts['mr09-drafts/release/mr09-release-manifest.v1.json']
  const candidate = artifacts['mr09-drafts/release/review-revisions/mr09-release-package.v4.candidate.json']
  const sealed = artifacts['supabase/operations/file-retention-package1/merge-replay-result.json'].completed
  assert.equal(sealed.length, 281)
  const original = [...old.canonical_dependency_order.map(x => ({ path: x.path, hash: x.source_sha256 })), ...candidate.mr09_forward_order.map(x => ({ path: x.artifact, hash: x.sha256 }))]
  for (let i = 0; i < original.length; i++) { assert.equal(sealed[i].path, original[i].path); assert.equal(sealed[i].sha256, original[i].hash) }
  const files = readdirSync(resolve(sourceRoot, 'supabase/migrations')).filter(name => /^\d{14}_.+\.sql$/.test(name)).sort()
  const contracts = roleContracts(), used = new Set()
  const plan = sealed.map(entry => {
    const name = basename(entry.path)
    const matches = files.filter(file => file === name || file.slice(15) === name.slice(15))
    assert.equal(matches.length, 1, 'Require an unambiguous current source for ' + entry.path)
    const path = 'supabase/migrations/' + matches[0], bytes = readFileSync(resolve(sourceRoot, path))
    assert.ok(!used.has(path), 'Never apply one logical migration twice')
    used.add(path)
    const integratedManual = entry.path.startsWith('mr09-drafts/')
    // Current integrated Manual sources are authoritative; never substitute the old draft body.
    if (!integratedManual) assert.ok([sha(bytes), sha(lf(bytes))].includes(entry.sha256), 'Historical alias body differs: ' + path)
    return { path, historicalPath: entry.path, historicalSha256: entry.sha256, sha256: sha(bytes), sha256Lf: sha(lf(bytes)), currentIntegratedManual: integratedManual, contract: contracts[entry.path] ?? null }
  })
  for (const name of files) {
    const path = 'supabase/migrations/' + name
    if (used.has(path)) continue
    assert.ok(name > '20261201152000_', 'Unreviewed predecessor not covered by historical order: ' + name)
    const bytes = readFileSync(resolve(sourceRoot, path))
    let contract = contracts[path] ?? null
    if (name === '20261201170000_claim_release_managed_receipt_visibility.sql') {
      assert.equal(sha(lf(bytes)), '9abc323d655b9adba0f710b31f78c3879c4abd22d667359466bd1ea3d96b5530')
      contract = { creates: [{ role: 'swiftpress_release_receipt_owner' }] }
    }
    plan.push({ path, sha256: sha(bytes), sha256Lf: sha(lf(bytes)), historicalPath: null, contract })
    used.add(path)
  }
  assert.equal(plan.length, files.length)
  assert.equal(new Set(plan.map(x => basename(x.path).slice(0, 14))).size, files.length)
  return { method: 'Genuine pinned historical dependency order; current integrated SQL; current chronological successor tail. NOT raw filename-order replay.', pins, plan }
}

const borrowed = {
  '20261201100000': { role: 'swiftpress_registered_order_owner', inherit: true, set: false },
  '20261201110000': { role: 'swiftpress_registered_order_owner', inherit: true, set: false },
  '20261201111000': { role: 'swiftpress_function_owner', inherit: false, set: true },
  '20261201111500': { role: 'swiftpress_function_owner', inherit: false, set: true },
}
export async function membershipSnapshot() {
  return JSON.parse(await sql(`SELECT jsonb_build_object('context',jsonb_build_object('version',current_setting('server_version_num')::int,'installer',current_user,
 'superuser',(SELECT rolsuper FROM pg_roles WHERE rolname=current_user),'createrole',(SELECT rolcreaterole FROM pg_roles WHERE rolname=current_user),
 'selfGrant',current_setting('createrole_self_grant'),'bootstrap',(SELECT rolname FROM pg_roles WHERE oid=10),'bootstrapSuper',(SELECT rolsuper FROM pg_roles WHERE oid=10)),
 'roles',(SELECT jsonb_agg(jsonb_build_object('name',rolname,'superuser',rolsuper,'createdb',rolcreatedb,'createrole',rolcreaterole,'inherit',rolinherit,'login',rolcanlogin,'replication',rolreplication,'bypassrls',rolbypassrls) ORDER BY rolname) FROM pg_roles),
 'members',(SELECT coalesce(jsonb_agg(jsonb_build_object('role',pg_get_userbyid(roleid),'member',pg_get_userbyid(member),'grantor',pg_get_userbyid(grantor),'admin',admin_option,'inherit',inherit_option,'set',set_option) ORDER BY roleid,member,grantor),'[]'::jsonb) FROM pg_auth_members));`))
}
export function verifyMemberships(contract, before, after) {
  const dropped = contract?.drop ?? [], created = (contract?.creates ?? []).map(x => x.role).filter(name => !before.roles.some(r => r.name === name))
  assert.deepEqual(after.roles.map(x => x.name).sort(), [...before.roles.map(x => x.name).filter(name => !dropped.includes(name)), ...created].sort())
  for (const role of before.roles.filter(x => !dropped.includes(x.name))) assert.deepEqual(after.roles.find(x => x.name === role.name), role, 'Existing role attributes changed')
  let expected = before.members.filter(m => ![m.role, m.member, m.grantor].some(name => dropped.includes(name)))
  for (const role of created) {
    const c = before.context
    assert.ok(c.version >= 170000 && c.version < 180000 && c.installer === 'postgres' && !c.superuser && c.createrole && c.selfGrant === '' && c.bootstrapSuper)
    assert.deepEqual(after.roles.find(x => x.name === role), { name: role, superuser: false, createdb: false, createrole: false, inherit: false, login: false, replication: false, bypassrls: false })
    expected.push({ role, member: c.installer, grantor: c.bootstrap, admin: true, inherit: false, set: false })
  }
  for (const [role, member] of contract?.remove ?? []) expected = expected.filter(m => !(m.role === role && m.member === member && m.grantor === 'postgres'))
  for (const [role, member, inherit, set] of contract?.add ?? []) {
    expected = expected.filter(m => !(m.role === role && m.member === member && m.grantor === 'postgres'))
    expected.push({ role, member, grantor: 'postgres', admin: false, inherit, set })
  }
  const canonical = rows => rows.map(m => JSON.stringify([m.role, m.member, m.grantor, m.admin, m.inherit, m.set])).sort()
  assert.deepEqual(canonical(after.members), canonical(expected), 'Unexpected role authority; never silently broaden installation grants')
}

export function preparePlatform() {
  assert.ok(!existsSync(resolve(workdir, 'supabase/config.toml')), 'Use fresh task-owned resources, not an existing or ambiguous stack')
  const found = docker(['ps', '-a', '--filter', `name=${project}`, '--format', '{{.Names}}'])
  assert.equal(found, '', 'Task resource name already exists')
  mkdirSync(resolve(workdir, 'supabase/migrations'), { recursive: true })
  let config = readFileSync(resolve(root, 'supabase/config.toml'), 'utf8').replace('project_id = "swiftpress"', `project_id = "${project}"`)
  for (let suffix = 0; suffix <= 9; suffix++) config = config.replaceAll('5432' + suffix, '5838' + suffix)
  config = config.replace('inspector_port = 8083', 'inspector_port = 5883')
  config = config.replace(/(\[db.seed\][\s\S]*?enabled = )true/, '$1false')
  writeFileSync(resolve(workdir, 'supabase/config.toml'), config)
  cpSync(resolve(root, 'supabase/templates'), resolve(workdir, 'supabase/templates'), { recursive: true })
  // Platform schemas only here. replay() executes EVERY current application migration, none is marked applied in advance.
  jsonFile('platform-bootstrap.json', { project, workdir: relative(root, workdir), applicationMigrations: 'Executed separately by replay, with source and authority verification', ports: '58380-58389' })
}

export function bindLoopback() {
  assert.ok(existsSync(resolve(evidence, 'platform-bootstrap.json')))
  assert.ok(!existsSync(resolve(evidence, 'dependency-replay.json')), 'Only repair publishing before any application migration starts')
  const results = []
  for (const [service, internalPort, hostPort] of [['db', '5432', '58382'], ['kong', '8000', '58381']]) {
    const name = `supabase_${service}_${project}`
    const original = JSON.parse(docker(['inspect', '--format', '{{json .}}', name]))
    assert.equal(original.Name, '/' + name)
    assert.equal(original.Config.Labels['com.supabase.cli.project'], project)
    assert.equal(resolve(original.Config.Labels['com.supabase.cli.workdir']), workdir)
    assert.equal(Object.keys(original.HostConfig.PortBindings).length, 1)
    const actualBindings = Object.values(original.NetworkSettings.Ports).flatMap(bindings => bindings ?? [])
    if (actualBindings.length && actualBindings.every(binding => binding.HostIp === '127.0.0.1')) {
      results.push({ container: name, publishedPort: hostPort, hostIp: '127.0.0.1', alreadyLoopback: true })
      continue
    }
    const network = Object.keys(original.NetworkSettings.Networks)
    assert.equal(network.length, 1)
    assert.ok(network[0].includes(project))
    const options = ['create', '--name', name, '--network', network[0], '--publish', `127.0.0.1:${hostPort}:${internalPort}`]
    // CLI writes gateway TLS and routing files into the writable container layer.
    // Keep their original tar metadata in memory; never log or persist key contents.
    const generated = []
    if (service === 'kong') for (const key of ['KONG_SSL_CERT', 'KONG_SSL_CERT_KEY', 'KONG_DECLARATIVE_CONFIG']) {
      const path = original.Config.Env.find(value => value.startsWith(key + '='))?.slice(key.length + 1)
      assert.ok(path?.startsWith('/home/kong/'), 'Expected CLI-owned gateway file')
      generated.push({ path, archive: run('docker', ['cp', '-a', `${name}:${path}`, '-'], { encoding: null }) })
    }
    for (const alias of original.NetworkSettings.Networks[network[0]].Aliases ?? []) options.push('--network-alias', alias)
    for (const [key, value] of Object.entries(original.Config.Labels)) options.push('--label', `${key}=${value}`)
    for (const value of original.Config.Env ?? []) options.push('--env', value)
    for (const mount of original.Mounts) {
      if (mount.Type === 'volume') assert.ok(mount.Name.includes(project), 'Refuse any unrelated data volume')
      else assert.ok(resolve(mount.Source).startsWith(workdir), 'Refuse unrelated bind mounts')
      options.push('--mount', `type=${mount.Type},source=${mount.Type === 'volume' ? mount.Name : mount.Source},target=${mount.Destination}${mount.RW ? '' : ',readonly'}`)
    }
    if (original.Config.User) options.push('--user', original.Config.User)
    if (original.Config.WorkingDir) options.push('--workdir', original.Config.WorkingDir)
    if (original.HostConfig.ShmSize) options.push('--shm-size', String(original.HostConfig.ShmSize))
    if (original.HostConfig.RestartPolicy?.Name) options.push('--restart', original.HostConfig.RestartPolicy.Name)
    const health = original.Config.Healthcheck
    if (health?.Test?.[0] === 'CMD-SHELL') {
      options.push('--health-cmd', health.Test[1])
      if (health.Interval) options.push('--health-interval', health.Interval + 'ns')
      if (health.Timeout) options.push('--health-timeout', health.Timeout + 'ns')
      if (health.Retries) options.push('--health-retries', String(health.Retries))
    }
    const entrypoint = original.Config.Entrypoint ?? []
    if (entrypoint.length) options.push('--entrypoint', entrypoint[0])
    options.push(original.Config.Image, ...entrypoint.slice(1), ...(original.Config.Cmd ?? []))
    docker(['stop', name]); docker(['rm', name]) // Exact task-owned container only; volumes remain intact.
    docker(options)
    for (const file of generated) run('docker', ['cp', '-a', '-', `${name}:/home/kong`], { input: file.archive, encoding: null })
    docker(['start', name])
    const after = JSON.parse(docker(['inspect', '--format', '{{json .}}', name]))
    const envMap = values => Object.fromEntries(values.map(value => [value.slice(0, value.indexOf('=')), value.slice(value.indexOf('=') + 1)]).sort(([a], [b]) => a.localeCompare(b)))
    // Environment ordering is immaterial; compare every key and exact value without logging credentials.
    assert.ok(JSON.stringify(envMap(after.Config.Env)) === JSON.stringify(envMap(original.Config.Env)), 'Task rebind must preserve every environment value')
    assert.deepEqual(after.Config.Cmd, original.Config.Cmd)
    for (const bindings of Object.values(after.NetworkSettings.Ports)) for (const binding of bindings ?? []) assert.equal(binding.HostIp, '127.0.0.1')
    results.push({ container: name, publishedPort: hostPort, hostIp: '127.0.0.1', environmentPreserved: true, volumesPreserved: true })
  }
  jsonFile('loopback-bindings.json', results)
}

export async function cloneHistoricalMetadata() {
  // Read a consistent stopped, labelled synthetic proof database without starting or changing its container.
  const source = 'swiftpress-complete-preflight-176-20261104'
  const target = project + '-historical-metadata'
  const original = JSON.parse(docker(['inspect', '--format', '{{json .}}', source]))
  assert.equal(original.State.Running, false)
  assert.equal(original.Config.Labels['swiftpress.package'], 'consolidated-correction-20261103')
  assert.equal(original.HostConfig.NetworkMode, 'none')
  assert.equal(original.Mounts.length, 0)
  assert.equal(docker(['ps', '-a', '--filter', `name=^/${target}$`, '--format', '{{.Names}}']), '')
  const data = (original.Config.Env.find(value => value.startsWith('PGDATA=')) ?? 'PGDATA=/var/lib/postgresql/data').slice(7)
  assert.ok(data.startsWith('/var/lib/postgresql/'))
  docker(['create', '--name', target, '--label', `swiftpress.task=${project}`, '--network', 'none', '--memory', '768m', '--user', 'postgres', '--entrypoint', 'postgres', original.Image, '-D', data, '-c', "listen_addresses="])
  // Include the data directory entry, not only its contents, to preserve its restrictive Unix mode.
  const read = spawn('docker', ['cp', '-a', `${source}:${data}`, '-'], { stdio: ['ignore', 'pipe', 'pipe'], windowsHide: true })
  const write = spawn('docker', ['cp', '-a', '-', `${target}:${dirname(data).replaceAll('\\', '/')}`], { stdio: ['pipe', 'ignore', 'pipe'], windowsHide: true })
  const success = child => new Promise((resolve, reject) => { let errors = ''; child.stderr.on('data', b => { errors += String(b) }); child.on('error', reject); child.on('exit', code => code === 0 ? resolve() : reject(new Error('Task-only metadata copy failed: ' + errors))) })
  const complete = [success(read), success(write)]
  await pipeline(read.stdout, write.stdin)
  await Promise.all(complete)
  docker(['start', target])
  const own = JSON.parse(docker(['inspect', '--format', '{{json .}}', target]))
  assert.equal(own.Config.Labels['swiftpress.task'], project)
  assert.equal(own.HostConfig.NetworkMode, 'none')
  assert.equal(Object.keys(own.HostConfig.PortBindings ?? {}).length, 0)
  jsonFile('historical-metadata-clone.json', { source, sourceStarted: false, sourceMutated: false, taskOwnedClone: target, network: 'none', dataUse: 'Aggregate emptiness checks and catalog metadata only; no application rows consumed' })
  console.log('Task-owned historical metadata copy started; original remains stopped and unchanged.')
}

export async function replay() {
  const journalPath = resolve(evidence, 'dependency-replay.json')
  assert.ok(!existsSync(journalPath), 'No blind retry/resume after uncertain SQL; create a fresh task-owned stack')
  const source = buildReplayPlan()
  jsonFile('source-plan.json', source)
  const staged = resolve(evidence, 'execution-sql')
  mkdirSync(staged, { recursive: true })
  for (const item of source.plan) {
    const bytes = readFileSync(resolve(root, item.path))
    assert.equal(sha(bytes), item.sha256)
    writeFileSync(resolve(staged, basename(item.path)), lf(bytes))
  }
  assertOwned()
  docker(['cp', staged, `${container}:/tmp/unified-order-execution-sql`])
  assert.equal(await sql("SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE';"), '0')
  if (await sql("SELECT to_regclass('supabase_migrations.schema_migrations') IS NULL;") === 't') {
    // Same empty migration journal created by the existing pinned replay runner, not an application prerequisite.
    await sql('CREATE SCHEMA IF NOT EXISTS supabase_migrations; CREATE TABLE supabase_migrations.schema_migrations(version text PRIMARY KEY,statements text[],name text);')
  }
  assert.equal(await sql('SELECT count(*) FROM supabase_migrations.schema_migrations;'), '0')
  const result = { method: source.method, project, serialization: 'Current source, LF transport matching Git; native psql file input handles UTF-8 BOM; source files unchanged', rawChronologicalReplay: false, completed: [], passed: false }
  result.humanApproval = { historicalDependencyOrder: true, taskOnlyGuestSessionAclPrerequisite: true, source: 'Explicit Human reply on 2026-11-15; no protected source changes authorized' }
  jsonFile('dependency-replay.json', result)
  for (const item of source.plan) {
    const bytes = readFileSync(resolve(root, item.path))
    assert.equal(sha(bytes), item.sha256, 'Source changed after preflight')
    const version = basename(item.path).slice(0, 14), authority = borrowed[version]
    const before = await membershipSnapshot()
    result.inFlight = { path: item.path, sqlStarted: false, sqlReturnedSuccess: false, ledgerRecorded: false }
    jsonFile('dependency-replay.json', result)
    try {
      if (version === '20261201165200') {
        const prerequisite = readFileSync(resolve(evidence, 'ARCHITECTURE_REVIEW_ONLY_guest_session_qa_bootstrap_v2.sql'))
        assert.equal(sha(prerequisite), '9b4c05a7cde8c161e2a47f828215875e2eef97cb4b63cf6344b0909daef64337', 'Execute only the exact reviewed and approved prerequisite including DELETE')
        assertOwned()
        docker(['cp', resolve(evidence, 'ARCHITECTURE_REVIEW_ONLY_guest_session_qa_bootstrap_v2.sql'), `${container}:/tmp/approved-guest-session-qa-prerequisite.sql`])
        await sql(`SET swiftpress.unified_qa_project=${q(project)};\n\\i /tmp/approved-guest-session-qa-prerequisite.sql`)
        result.approvedPrerequisite = { sha256: sha(prerequisite), executed: true, beforeSource: item.path, migrationHistoryRecordAdded: false }
        jsonFile('dependency-replay.json', result)
      }
      if (authority) {
        assert.equal(item.sha256Lf, item.contract.sha256_lf, 'Borrowed authority requires exact source-pinned predecessor')
        assert.equal(item.contract.borrowed.length, 1)
        assert.equal(item.contract.borrowed[0].role, authority.role)
      }
      try {
        if (authority) await sql(`GRANT ${ident(authority.role)} TO postgres WITH ADMIN FALSE,INHERIT ${authority.inherit},SET ${authority.set} GRANTED BY postgres;`)
        result.inFlight.sqlStarted = true; jsonFile('dependency-replay.json', result)
        // psql must see a new file boundary: it strips a UTF-8 BOM only at the start of a file.
        await sql(`\\i /tmp/unified-order-execution-sql/${basename(item.path)}`)
        await sql('DISCARD ALL;') // Match the pinned runner's fresh connection between migrations.
        result.inFlight.sqlReturnedSuccess = true; jsonFile('dependency-replay.json', result)
      } finally {
        if (authority) {
          const prior = before.members.find(m => m.role === authority.role && m.member === 'postgres' && m.grantor === 'postgres')
          await sql(prior ? `GRANT ${ident(authority.role)} TO postgres WITH ADMIN ${prior.admin},INHERIT ${prior.inherit},SET ${prior.set} GRANTED BY postgres;` : `REVOKE ${ident(authority.role)} FROM postgres GRANTED BY postgres;`)
        }
      }
      verifyMemberships(item.contract, before, await membershipSnapshot())
      // This is a truthful record of the exact SQL just executed successfully, never a synthetic predecessor record.
      await sql(`INSERT INTO supabase_migrations.schema_migrations(version,name,statements) VALUES(${q(version)},${q(basename(item.path))},ARRAY[${q(lf(bytes))}]);`)
      result.inFlight.ledgerRecorded = true
      result.completed.push({ path: item.path, sha256: item.sha256, authorityRestored: true })
      delete result.inFlight
      jsonFile('dependency-replay.json', result)
      if (result.completed.length % 25 === 0) console.log(`Executed current migrations ${result.completed.length}/${source.plan.length}`)
    } catch (error) {
      result.failure = { path: item.path, message: error.message }; jsonFile('dependency-replay.json', result); throw error
    }
  }
  assert.equal(Number(await sql('SELECT count(*) FROM supabase_migrations.schema_migrations;')), source.plan.length)
  const ledger = JSON.parse(await sql("SELECT json_agg(version ORDER BY version) FROM supabase_migrations.schema_migrations;"))
  assert.deepEqual(ledger, source.plan.map(x => basename(x.path).slice(0, 14)).sort())
  result.passed = true
  result.schema = JSON.parse(await sql("SELECT jsonb_build_object('public_base_tables',(SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),'executions',to_regclass('swiftpress_abandoned_drafts.executions')::text,'retry_path_due',to_regprocedure('swiftpress_abandoned_draft_discovery.retry_path_due(uuid)')::text);"))
  jsonFile('dependency-replay.json', result)
  await sql("NOTIFY pgrst,'reload schema';")
  console.log(JSON.stringify({ executed: result.completed.length, ...result.schema, rawFilenameOrderFixed: false }))
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const command = process.argv[2]
  if (command === 'plan') { const plan = buildReplayPlan(); jsonFile('source-plan.json', plan); console.log(JSON.stringify({ sources: plan.plan.length, method: plan.method })) }
  else if (command === 'prepare') preparePlatform()
  else if (command === 'loopback') bindLoopback()
  else if (command === 'provider') { try { await providerBootstrap() } finally { closeSql() } }
  else if (command === 'historical-metadata') await cloneHistoricalMetadata()
  else if (command === 'replay') { try { await replay() } finally { closeSql() } }
  else throw new Error('Use plan, prepare, loopback, provider, or replay; platform start/stop remains explicit and task-scoped')
}
