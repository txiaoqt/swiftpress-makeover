/** Fixed, disposable LOCAL platform only. No hosted URL, shared reset or pruning.
 * Run --init once after creating swiftpress-retention-canonical-p1-db with
 * label swiftpress.package=trusted-file-cleaner-p1-canonical and --network none.
 * Starts only two owned platform containers; no published ports or external network.
 */
import assert from 'node:assert/strict'
import { randomBytes, createHmac } from 'node:crypto'
import { spawnSync } from 'node:child_process'
export const db = 'swiftpress-retention-canonical-p1-db'
export const storage = 'swiftpress-retention-p1-storage'
export function docker(args, input) {
  const r = spawnSync('docker', args, { input, encoding: 'utf8', timeout: 120000, maxBuffer: 8 * 1024 * 1024 })
  if (r.error) throw r.error
  // Never print arguments, env, JWTs or passwords on failure.
  assert.equal(r.status, 0, r.stderr)
  return r.stdout.trim()
}
export function sql(input, user = 'postgres') {
  return docker(['exec', '-i', db, 'psql', '-U', user, '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], input)
}
export function verify() {
  const x = JSON.parse(docker(['inspect', '--format', '{{json .}}', db]))
  assert.equal(x.Config.Labels['swiftpress.package'], 'trusted-file-cleaner-p1-canonical')
  assert.equal(x.HostConfig.NetworkMode, 'none')
  assert.equal(sql("SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database();"), 'SWIFTPRESS_RETENTION_P1_CANONICAL_DISPOSABLE')
}
export function storageRequest(method, path, body, extra = {}) {
  assert.ok(path.startsWith('/') && !path.includes('://'))
  const script = `const x=JSON.parse(require('fs').readFileSync(0,'utf8'));const h={Authorization:'Bearer '+process.env.SERVICE_KEY,apikey:process.env.SERVICE_KEY,...x.extra};if(x.body!==undefined)h['Content-Type']=typeof x.body==='string'?'application/pdf':'application/json';fetch('http://127.0.0.1:5000'+x.path,{method:x.method,headers:h,body:x.body===undefined?undefined:typeof x.body==='string'?x.body:JSON.stringify(x.body)}).then(async r=>console.log(JSON.stringify({status:r.status,headers:Object.fromEntries(r.headers),body:await r.text()}))).catch(()=>process.exit(2))`
  return JSON.parse(docker(['exec', '-i', storage, 'node', '-e', script], JSON.stringify({ method, path, body, extra })))
}
if (process.argv[1]?.endsWith('256_local_environment.mjs')) {
  assert.equal(process.argv[2], '--init')
  verify()
  assert.equal(sql("SELECT count(*) FROM pg_tables WHERE schemaname='public';"), '0')
  const secret = randomBytes(48).toString('hex'), password = randomBytes(24).toString('hex')
  const jwt = role => {
    const p = [Buffer.from('{"alg":"HS256","typ":"JWT"}').toString('base64url'),
      Buffer.from(JSON.stringify({ role, iss: 'supabase', iat: Math.floor(Date.now()/1000), exp: Math.floor(Date.now()/1000)+86400 })).toString('base64url')].join('.')
    return p+'.'+createHmac('sha256',secret).update(p).digest('base64url')
  }
  sql(`ALTER ROLE supabase_storage_admin PASSWORD '${password}'; ALTER ROLE supabase_auth_admin PASSWORD '${password}';`, 'supabase_admin')
  function start(name, image, env, memory) {
    docker(['run','--detach','--name',name,'--label','swiftpress.package=trusted-file-cleaner-p1-canonical',
      '--network',`container:${db}`,'--memory',memory,...Object.entries(env).flatMap(([k,v])=>['-e',`${k}=${v}`]),image])
  }
  start(storage,'public.ecr.aws/supabase/storage-api:v1.80.2',{
    DATABASE_URL:`postgres://supabase_storage_admin:${password}@127.0.0.1:5432/postgres`,
    ANON_KEY:jwt('anon'),SERVICE_KEY:jwt('service_role'),PGRST_JWT_SECRET:secret,AUTH_JWT_SECRET:secret,
    POSTGREST_URL:'http://127.0.0.1:3000',STORAGE_BACKEND:'file',FILE_STORAGE_BACKEND_PATH:'/var/lib/storage',
    TENANT_ID:'retention-p1-local',REGION:'local',GLOBAL_S3_BUCKET:'retention-p1-local',
    ENABLE_IMAGE_TRANSFORMATION:'false',FILE_SIZE_LIMIT:'52428800',LOG_LEVEL:'error',DB_INSTALL_ROLES:'false',
  },'256m')
  start('swiftpress-retention-p1-auth','public.ecr.aws/supabase/gotrue:v2.197.0',{
    GOTRUE_DB_DRIVER:'postgres',GOTRUE_DB_DATABASE_URL:`postgres://supabase_auth_admin:${password}@127.0.0.1:5432/postgres`,
    GOTRUE_API_HOST:'0.0.0.0',GOTRUE_API_PORT:'9999',API_EXTERNAL_URL:'http://127.0.0.1:9999',
    GOTRUE_SITE_URL:'http://127.0.0.1:3000',GOTRUE_JWT_SECRET:secret,GOTRUE_JWT_ADMIN_ROLES:'service_role',
    GOTRUE_DISABLE_SIGNUP:'true',GOTRUE_LOG_LEVEL:'error',
  },'128m')
  console.log('Owned local Storage v1.80.2 and Auth started; no exposed ports or copied credentials.')
}
