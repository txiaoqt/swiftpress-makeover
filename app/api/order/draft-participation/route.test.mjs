import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
const source = readFileSync(new URL('./route.ts', import.meta.url), 'utf8')
const id = '00000000-0000-4000-8000-000000233101'
const generation = '00000000-0000-4000-8000-000000233999'
const body = { submissionId: id, participantId: id, generation: null, action: 'join' }
function setup({ enabled = true, authenticated = true, error = null, data = { protocol: 1, generation } } = {}) {
  let clients = 0
  const calls = [], exports = {}
  const mocks = {
    '../../../../lib/order/registered-order-rpc-diagnostic': { logRegisteredOrderRpcDiagnostic() {} },
    '@/web/edge/runtime.mjs': { PortalResponse: { json: (value, init) => Response.json(value, init) } },
    '../../../../lib/supabase/server': { createClient: async () => {
      clients++
      return { auth: { getClaims: async () => ({ data: authenticated ? { claims: { sub: id } } : null }) },
        rpc: (name, args) => { calls.push({ name, args }); return { abortSignal: async () => ({ data, error }) } } }
    } },
  }
  vm.runInNewContext(ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, require: (name) => mocks[name], process: { env: {
    SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED: enabled ? 'true' : undefined,
  } }, AbortSignal, URL, TextDecoder })
  return { post: exports.POST, calls, clients: () => clients }
}
function request(value = body, origin = 'http://localhost:3000') {
  return new Request('http://localhost:3000/api/order/draft-participation', {
    method: 'POST', headers: { Origin: origin, 'Content-Type': 'application/json' },
    body: typeof value === 'string' ? value : JSON.stringify(value),
  })
}
test('disabled participation endpoint has no database side effects', async () => {
  const state = setup({ enabled: false })
  assert.equal((await state.post(request())).status, 404)
  assert.equal(state.clients(), 0)
})
test('cross-origin participation cannot access authentication or RPCs', async () => {
  const state = setup()
  assert.equal((await state.post(request(body, 'https://unrelated.invalid'))).status, 403)
  assert.equal(state.clients(), 0)
})
test('body bytes are bounded even without a content-length header', async () => {
  const state = setup()
  assert.equal((await state.post(request('x'.repeat(2049)))).status, 413)
  assert.equal(state.clients(), 0)
})
test('unknown input fields cannot carry client authority', async () => {
  const state = setup()
  assert.equal((await state.post(request({ ...body, customerId: id }))).status, 400)
  assert.equal(state.calls.length, 0)
})
test('unauthenticated request cannot renew a participant', async () => {
  const state = setup({ authenticated: false })
  assert.equal((await state.post(request())).status, 401)
  assert.equal(state.calls.length, 0)
})
test('authenticated request uses only the protected participation RPC', async () => {
  const state = setup()
  const result = await state.post(request())
  assert.equal(result.status, 200)
  assert.equal(result.headers.get('cache-control'), 'no-store')
  assert.deepEqual(await result.json(), { protocol: 1, generation })
  assert.equal(state.calls[0].name, 'registered_draft_participation')
  assert.equal(state.calls[0].args.p_generation, null)
})
test('missing RPC and stale generations never fall back to browser authority', async () => {
  for (const [code, status] of [['PGRST202', 503], ['42883', 503], ['PT409', 409], ['42501', 403]]) {
    const state = setup({ error: { code } })
    assert.equal((await state.post(request())).status, status)
    assert.equal(state.calls.length, 1)
  }
})
test('malformed present database response fails closed', async () => {
  const state = setup({ data: { protocol: 1, generation: 'invented' } })
  assert.equal((await state.post(request())).status, 503)
})
