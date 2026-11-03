/** Synthetic-only provider fixture. No hosted URL, published port, shared DB or reset.
 * PostgreSQL has network=none; Storage shares only its loopback namespace.
 * Fixed names/labels and image allowlist are checked before every operation.
 */
import assert from 'node:assert/strict'
import { createHmac, randomBytes } from 'node:crypto'
import { spawn, spawnSync } from 'node:child_process'
import { mkdirSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

export const versions = ['1.80.2', '1.84.25']
export const label = 'swiftpress-storage-generation-qualification-v1'
export const evidenceRoot = join(tmpdir(), 'SwiftPress-Storage-Qualification-20261103')
export function docker(args, input) {
  const r = spawnSync('docker', args, { input, encoding: 'utf8', timeout: 120_000, maxBuffer: 8 * 1024 * 1024 })
  if (r.error) throw r.error
  assert.equal(r.status, 0, r.stderr || 'Isolated Docker operation failed')
  return r.stdout.trim()
}
export function fixture(version, backend = 'file') {
  assert.ok(versions.includes(version), 'Unsupported fixture version')
  assert.ok(['file', 's3-fault'].includes(backend), 'Unsupported fixture backend')
  const suffix = version.replaceAll('.', '-') + (backend === 'file' ? '' : '-s3-fault')
  const db = `swiftpress-storage-qualification-${suffix}-db`
  const storage = `swiftpress-storage-qualification-${suffix}-api`
  function verify() {
    const dbId = docker(['inspect', '--format', '{{.Id}}', db])
    for (const name of [db, storage]) {
      const x = JSON.parse(docker(['inspect', '--format', '{{json .}}', name]))
      assert.equal(x.Config.Labels['swiftpress.fixture'], label)
      assert.equal(x.Config.Labels['swiftpress.provider'], version)
      assert.deepEqual(x.HostConfig.PortBindings ?? {}, {})
      assert.equal(x.HostConfig.NetworkMode, name === db ? 'none' : `container:${dbId}`)
      assert.equal(x.Config.Image, name === db ? 'postgres:17' : `public.ecr.aws/supabase/storage-api:v${version}`)
    }
  }
  function sql(input) {
    verify()
    return docker(['exec', '-i', db, 'psql', '-X', '-U', 'postgres', '-d', 'postgres', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], input)
  }
  // Request credentials exist only inside the owned container. Never accept a URL.
  const requestScript = `const x=JSON.parse(require('fs').readFileSync(0,'utf8'));if(!x.path.startsWith('/')||x.path.includes('://'))process.exit(2);const key=x.actor==='authenticated'?process.env.TEST_AUTH_KEY:x.actor==='anon'?process.env.TEST_ANON_KEY:process.env.TEST_SERVICE_KEY;const headers={apikey:key,Authorization:'Bearer '+key,...x.headers};if(x.body!==undefined)headers['Content-Type']=typeof x.body==='string'?'application/pdf':'application/json';fetch('http://127.0.0.1:5000'+x.path,{method:x.method,headers,body:x.body===undefined?undefined:typeof x.body==='string'?x.body:JSON.stringify(x.body)}).then(async r=>console.log(JSON.stringify({status:r.status,headers:Object.fromEntries(r.headers),body:await r.text()}))).catch(e=>{console.error(e.name);process.exit(1)})`
  function request(method, path, body, headers = {}, actor = 'service_role') {
    verify()
    return JSON.parse(docker(['exec', '-i', storage, 'node', '-e', requestScript], JSON.stringify({ method, path, body, headers, actor })))
  }
  function requestAsync(method, path, body, headers = {}, actor = 'service_role') {
    verify()
    const child = spawn('docker', ['exec', '-i', storage, 'node', '-e', requestScript], { stdio: ['pipe', 'pipe', 'pipe'] })
    let stdout = '', stderr = ''
    child.stdout.on('data', b => { stdout += b })
    child.stderr.on('data', b => { stderr += b })
    child.stdin.end(JSON.stringify({ method, path, body, headers, actor }))
    return new Promise((resolve, reject) => {
      child.on('error', reject)
      child.on('close', code => code === 0 ? resolve(JSON.parse(stdout)) : reject(new Error(stderr || 'Local request failed')))
    })
  }
  function backendExists(path, versionId) {
    verify()
    const code = `const x=JSON.parse(require('fs').readFileSync(0,'utf8'));console.log(require('fs').existsSync('/var/lib/storage/local-qualification/local-qualification/order-files/'+x.path+'/'+x.version))`
    return docker(['exec', '-i', storage, 'node', '-e', code], JSON.stringify({ path, version: versionId })) === 'true'
  }
  async function holdRow(path) {
    verify()
    const child = spawn('docker', ['exec', '-i', db, 'psql', '-X', '-U', 'postgres', '-qAt', '-v', 'ON_ERROR_STOP=1'], { stdio: ['pipe', 'pipe', 'pipe'] })
    let output = '', error = ''
    child.stdout.on('data', b => { output += b })
    child.stderr.on('data', b => { error += b })
    child.stdin.write(`BEGIN; SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name='${path.replaceAll("'", "''")}' FOR UPDATE; SELECT 'ROW_LOCKED';\n`)
    const deadline = Date.now() + 10_000
    while (!output.includes('ROW_LOCKED') && Date.now() < deadline) await new Promise(resolve => setTimeout(resolve, 20))
    assert.ok(output.includes('ROW_LOCKED'), error || 'Local row lock unavailable')
    return async () => {
      child.stdin.end('COMMIT;\n\\q\n')
      await new Promise((resolve, reject) => child.on('close', c => c === 0 ? resolve() : reject(new Error(error))))
    }
  }
  async function waitForLocks(count) {
    const deadline = Date.now() + 4000
    while (Date.now() < deadline) {
      // Container identity was verified before opening the competing requests.
      const n = Number(docker(['exec', db, 'psql', '-X', '-U', 'postgres', '-qAt', '-c', "SELECT count(*) FROM pg_stat_activity WHERE wait_event_type='Lock' AND datname='postgres';"]))
      if (n >= count) return
      await new Promise(resolve => setTimeout(resolve, 20))
    }
    throw new Error('Concurrent local requests did not reach the lock barrier')
  }
  return { version, db, storage, verify, sql, request, requestAsync, backendExists, holdRow, waitForLocks }
}

export async function init(version, backend = 'file') {
  const f = fixture(version, backend)
  for (const name of [f.db, f.storage]) {
    const r = spawnSync('docker', ['inspect', name], { encoding: 'utf8' })
    assert.notEqual(r.status, 0, 'Fixture already exists; preserve it and use --run, never reset')
  }
  mkdirSync(evidenceRoot, { recursive: true })
  const password = randomBytes(24).toString('hex'), secret = randomBytes(48).toString('hex')
  const token = role => {
    const parts = [Buffer.from('{"alg":"HS256","typ":"JWT"}').toString('base64url'), Buffer.from(JSON.stringify({ role, sub: '11111111-1111-4111-8111-111111111111', iss: 'local-qualification', exp: Math.floor(Date.now() / 1000) + 86400 })).toString('base64url')].join('.')
    return parts + '.' + createHmac('sha256', secret).update(parts).digest('base64url')
  }
  const dbEnv = join(evidenceRoot, `synthetic-db-${version}-${backend}.env`)
  const storageEnv = join(evidenceRoot, `synthetic-storage-${version}-${backend}.env`)
  writeFileSync(dbEnv, `POSTGRES_PASSWORD=${password}\n`)
  docker(['run', '--detach', '--name', f.db, '--label', `swiftpress.fixture=${label}`, '--label', `swiftpress.provider=${version}`, '--network', 'none', '--memory', '384m', '--env-file', dbEnv, 'postgres:17'])
  for (let n = 0; n < 30; n++) {
    const r = spawnSync('docker', ['exec', f.db, 'pg_isready', '-U', 'postgres'], { encoding: 'utf8' })
    if (r.status === 0) break
    await new Promise(resolve => setTimeout(resolve, 500))
  }
  const env = {
    DATABASE_URL: `postgres://postgres:${password}@127.0.0.1:5432/postgres`,
    AUTH_JWT_SECRET: secret, PGRST_JWT_SECRET: secret, AUTH_JWT_ALGORITHM: 'HS256',
    ANON_KEY: token('anon'), SERVICE_KEY: token('service_role'), TEST_SERVICE_KEY: token('service_role'),
    TEST_AUTH_KEY: token('authenticated'), TEST_ANON_KEY: token('anon'),
    STORAGE_BACKEND: 'file', FILE_STORAGE_BACKEND_PATH: '/var/lib/storage', STORAGE_FILE_BACKEND_PATH: '/var/lib/storage',
    TENANT_ID: 'local-qualification', REGION: 'local', GLOBAL_S3_BUCKET: 'local-qualification',
    STORAGE_S3_BUCKET: 'local-qualification', DB_INSTALL_ROLES: 'true', DB_SUPER_USER: 'postgres',
    FILE_SIZE_LIMIT: '52428800', UPLOAD_FILE_SIZE_LIMIT: '52428800',
    LOG_LEVEL: 'error', ENABLE_IMAGE_TRANSFORMATION: 'false', IMAGE_TRANSFORMATION_ENABLED: 'false',
    STORAGE_VERSIONING_ENABLED: 'true',
    ...(backend === 's3-fault' ? {
      STORAGE_BACKEND: 's3', STORAGE_S3_ENDPOINT: 'http://127.0.0.1:9000',
      STORAGE_S3_FORCE_PATH_STYLE: 'true', STORAGE_S3_REGION: 'us-east-1',
      AWS_ACCESS_KEY_ID: 'synthetic-isolated-key', AWS_SECRET_ACCESS_KEY: 'synthetic-isolated-secret',
    } : {}),
  }
  writeFileSync(storageEnv, Object.entries(env).map(([k, v]) => `${k}=${v}`).join('\n') + '\n')
  docker(['exec', '-i', f.db, 'psql', '-X', '-U', 'postgres', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], `CREATE SCHEMA auth; CREATE TABLE auth.users(id uuid PRIMARY KEY); CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$; CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.role',true),'') $$; CREATE EXTENSION IF NOT EXISTS pgcrypto;`)
  docker(['run', '--detach', '--name', f.storage, '--label', `swiftpress.fixture=${label}`, '--label', `swiftpress.provider=${version}`, '--network', `container:${f.db}`, '--memory', '384m', '--env-file', storageEnv, `public.ecr.aws/supabase/storage-api:v${version}`])
  for (let n = 0; n < 50; n++) {
    try { if (f.request('GET', '/version').status === 200) return f } catch { /* bounded local startup only */ }
    await new Promise(resolve => setTimeout(resolve, 500))
  }
  throw new Error('Isolated Storage startup failed; inspect owned-container logs')
}

if (process.argv[1]?.endsWith('storage-generation-fixture.mjs')) {
  assert.equal(process.argv[2], '--init')
  const f = await init(process.argv[3], process.argv[4])
  console.log(JSON.stringify({ version: f.version, isolated: true, db: f.db, storage: f.storage }))
}
