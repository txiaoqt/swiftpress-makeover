import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import vm from 'node:vm'
import { createRequire } from 'node:module'

const require = createRequire(import.meta.url)
function load(result) {
  let calls = 0
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./availability.ts', import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, AbortSignal, Map, Set, require: (name) => name === 'server-only' ? {} : {
    createAdminClient: () => ({ rpc: () => { calls++; return { abortSignal: async () => {
      if (result instanceof Error) throw result
      return result
    } } } }),
  } })
  return { ...exports, calls: () => calls }
}

test('only missing additive RPCs preserve baseline availability', async () => {
  for (const code of ['PGRST202', '42883', '42501', '57014']) {
    const loader = load({ error: { code }, data: null })
    assert.equal(await loader.isFileAvailable('file'), ['PGRST202', '42883'].includes(code))
  }
})

test('present availability is strict, complete, unique and bounded', async () => {
  for (const data of [null, {}, [], [{ file_id: 'other', state: 'available' }],
    [{ file_id: 'file', state: 'unknown' }], [{ file_id: 'file', state: 'available', extra: true }],
    [{ file_id: 'file', state: 'available' }, { file_id: 'file', state: 'available' }]]) {
    assert.equal(await load({ data, error: null }).isFileAvailable('file'), false)
  }
  for (const state of ['available', 'pending', 'unavailable', 'expired']) {
    const loader = load({ data: [{ file_id: 'file', state }], error: null })
    assert.equal(await loader.isFileAvailable('file'), state === 'available')
  }
  const loader = load(new Error('transport'))
  assert.equal(await loader.isFileAvailable('file'), false)
  await loader.getFileAvailability([])
  await loader.getFileAvailability(Array.from({ length: 26 }, (_, n) => `${n}`))
  assert.equal(loader.calls(), 1)
})

test('expiry message and hidden controls depend exclusively on confirmed state', () => {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL('../../components/order/file-availability.tsx', import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  }).outputText, { exports, require })
  const { renderToStaticMarkup } = require('react-dom/server')
  const children = require('react').createElement('a', { href: '/private' }, 'Download')
  for (const state of ['available', 'expired', 'pending', 'unavailable', undefined]) {
    const html = renderToStaticMarkup(exports.FileAvailabilityControls({ state, children }))
    assert.equal(html.includes('href='), state === 'available')
    assert.equal(html.includes('ⓘ Files have expired and are no longer available.'), state === 'expired')
    if (state !== 'available') assert.match(html, /text-xs text-slate-500/)
  }
})


test('Guest and Tarpaulin streams check lifecycle only after their existing authorization', async () => {
  const fileId = '00000000-0000-4000-8000-000000000001'
  const sha = 'a'.repeat(64)
  for (const guest of [true, false]) for (const authorized of [true, false]) {
    let availabilityCalls = 0, storageCalls = 0
    const exports = {}
    const admin = {
      rpc: async () => ({ data: authorized ? { file_id: fileId, version: 1, revision_sha256_hex: sha } : null, error: null }),
      storage: { from() { storageCalls++; throw new Error('must not reach Storage') } },
    }
    const path = guest ? '../../app/guest/api/files/[fileId]/canonical/route.ts' : '../../app/api/tarpaulin/[orderId]/revision/route.ts'
    vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
    }).outputText, { exports, Response, URL, Buffer, require: (name) => {
      if (name === 'node:crypto') return require(name)
      if (name.endsWith('/files/availability')) return { isFileAvailable: async () => { availabilityCalls++; return false } }
      if (name.endsWith('/auth/guest-session')) return { readGuestCredentials: async () => ({ sessionId: fileId, token: 'synthetic' }) }
      if (name.endsWith('/supabase/admin')) return { createAdminClient: () => admin }
      if (name.endsWith('/supabase/server')) return { createClient: async () => ({
        auth: { getClaims: async () => ({ data: { claims: { sub: fileId } }, error: null }) }, rpc: admin.rpc,
      }) }
      if (name.endsWith('/registered-customer-tarpaulin')) return { parseTarpaulinArtwork: (data) => data, tarpaulinUuid: /^[a-f0-9-]+$/, tarpaulinSha: /^[a-f0-9]{64}$/ }
      if (name.endsWith('/canonical-artifact')) return { resolveCanonicalArtifact() { throw new Error('must not resolve unavailable file') } }
      throw new Error(`Unexpected dependency ${name}`)
    } })
    const response = await exports.GET(new Request(`http://localhost.invalid?version=1&sha=${sha}`), {
      params: Promise.resolve(guest ? { fileId } : { orderId: fileId }),
    })
    assert.equal(response.status, authorized ? 409 : 404)
    assert.equal(availabilityCalls, authorized ? 1 : 0)
    assert.equal(storageCalls, 0)
  }
})
