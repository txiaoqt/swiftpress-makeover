import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { createRequire } from 'node:module'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const validFileId = '00000000-0000-4000-8000-000000000075'
const orderId = '00000000-0000-4000-8000-000000000076'
const content = Buffer.from([255, 216, 255, ...Buffer.from('synthetic private photo')])
const hash = createHash('sha256').update(content).digest('hex')

function loadRoute({ available = true, claims = { data: { claims: { sub: validFileId } }, error: null }, authorized = true, storageScope = 'registered' } = {}) {
  let privilegedCalls = 0
  const objectPath = storageScope === 'registered'
    ? 'registered/00000000-0000-4000-8000-000000000071/00000000-0000-4000-8000-000000000072/1'
    : 'walk-in/00000000-0000-4000-8000-000000000073/00000000-0000-4000-8000-000000000072/1'
  const requestClient = { auth: { getClaims: async () => claims }, rpc: async (name, args) => {
    assert.equal(name, 'can_access_photo_original')
    assert.deepEqual(args, { p_order_id: orderId, p_file_id: validFileId })
    return { data: authorized, error: null }
  } }
  const admin = { rpc: async (name, args) => {
    privilegedCalls += 1
    assert.equal(name, 'get_photo_original_for_secure_download')
    assert.deepEqual(args, { p_order_id: orderId, p_file_id: validFileId })
    return { data: { file_id: validFileId, order_id: orderId, original_file_name: 'Portrait.jpg', mime_type: 'image/jpeg', bucket: 'order-files', object_path: objectPath, sha256_hex: hash, storage_scope: storageScope }, error: null }
  }, storage: { from: (bucket) => ({ download: async (path) => {
    privilegedCalls += 1
    assert.equal(bucket, 'order-files'); assert.equal(path, objectPath)
    return { data: new Blob([content]), error: null }
  } }) } }
  const source = readFileSync(new URL('./route.ts', import.meta.url), 'utf8')
  const transpiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
  const cjsModule = { exports: {} }
  new Function('exports', 'require', 'module', transpiled)(cjsModule.exports, (specifier) => {
    if (specifier.endsWith('/lib/files/availability')) return { isFileAvailable: async () => available }
    if (specifier === 'node:crypto') return require(specifier)
    if (specifier.endsWith('/lib/supabase/server')) return { createClient: async () => requestClient }
    if (specifier.endsWith('/lib/supabase/admin')) return { createAdminClient: () => admin }
    throw new Error(`Unexpected dependency: ${specifier}`)
  }, cjsModule)
  return { GET: cjsModule.exports.GET, privilegedCalls: () => privilegedCalls }
}

function invoke(GET, requestedOrderId = orderId) {
  return GET(new Request(`http://localhost/api/photo-original/${validFileId}?orderId=${requestedOrderId}`), { params: Promise.resolve({ fileId: validFileId }) })
}

test('unauthenticated Photo download fails before privileged resolution', async () => {
  const route = loadRoute({ claims: { data: { claims: {} }, error: null } })
  assert.equal((await invoke(route.GET)).status, 404)
  assert.equal(route.privilegedCalls(), 0)
})

test('wrong customer, role, branch, order, or file authorization fails opaquely', async () => {
  const route = loadRoute({ authorized: false })
  assert.equal((await invoke(route.GET)).status, 404)
  assert.equal(route.privilegedCalls(), 0)
})

test('authorized Photo download streams only the resolved original with no-store headers', async () => {
  const route = loadRoute()
  const response = await invoke(route.GET)
  assert.equal(response.status, 200)
  assert.equal(response.headers.get('cache-control'), 'private, no-store, max-age=0')
  assert.equal(response.headers.get('content-type'), 'image/jpeg')
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), content)
  assert.equal(route.privilegedCalls(), 2)
})

test('authorized Guest Photo download accepts only the trusted walk-in origin', async () => {
  const route = loadRoute({ storageScope: 'walk_in_temporary' })
  const response = await invoke(route.GET)
  assert.equal(response.status, 200)
  assert.equal(response.headers.get('cache-control'), 'private, no-store, max-age=0')
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), content)
})


test('authorized unavailable Photo cannot resolve or download bytes', async () => {
  const route = loadRoute({ available: false })
  const response = await invoke(route.GET)
  assert.equal(response.status, 409)
  assert.equal(route.privilegedCalls(), 0)
})
