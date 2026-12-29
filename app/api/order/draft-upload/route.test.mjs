import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import vm from 'node:vm'
import ts from 'typescript'

const declaration = { submissionId: '00000000-0000-4000-8000-000000000001', originalFileName: 'large.pdf',
  mimeType: 'application/pdf', sizeBytes: 100 * 1024 * 1024 }
function scenario({ enabled = true, error = null } = {}) {
  const calls = []
  const exports = {}
  class PortalResponse extends Response {
    static json(value, init) { return new PortalResponse(JSON.stringify(value), init) }
  }
  const source = ts.transpileModule(readFileSync(new URL('./route.ts', import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText
  vm.runInNewContext(source, { exports, URL, Buffer, AbortSignal,
    process: { env: { SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED: enabled ? 'true' : 'false' } },
    require(name) {
      if (name === '@/web/edge/runtime.mjs') return { PortalResponse }
      if (name.endsWith('backend/rpc-failure')) return { reportRpcFailure: () => {} }
      if (name.endsWith('supabase/server')) return { createClient: async () => {
        calls.push('authenticated-client')
        return { rpc(name, args) { calls.push({ name, args }); return { abortSignal: async () => ({ error, data: { protocol: 1 } }) } } }
      } }
      if (name.endsWith('managed-upload-server')) return { attachManagedUploadEndpoint: (value) => {
        calls.push('attach-service-origin'); return value
      } }
      throw new Error(`Unexpected dependency ${name}`)
    },
  })
  const request = (body = declaration, origin = 'https://swiftpress.example') => new Request('https://swiftpress.example/api/order/draft-upload', {
    method: 'POST', headers: { Origin: origin, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  })
  return { post: exports.POST, calls, request }
}

test('disabled admission never creates a client or issues a capability', async () => {
  const s = scenario({ enabled: false })
  assert.equal((await s.post(s.request())).status, 404)
  assert.deepEqual(s.calls, [])
})

test('cross-origin requests fail before authentication or admission', async () => {
  const s = scenario()
  assert.equal((await s.post(s.request(declaration, 'https://foreign.example'))).status, 403)
  assert.deepEqual(s.calls, [])
})

test('large customer bodies cannot enter the Vercel declaration route', async () => {
  const s = scenario()
  assert.equal((await s.post(s.request({ ...declaration, bytes: 'x'.repeat(4096) }))).status, 400)
  assert.deepEqual(s.calls, [])
})

test('invalid declarations cannot issue a writer capability', async () => {
  const s = scenario()
  assert.equal((await s.post(s.request({ ...declaration, sizeBytes: -1 }))).status, 400)
  assert.deepEqual(s.calls, [])
})

test('database ownership or payment rejection never exposes admission', async () => {
  const s = scenario({ error: { code: '42501' } })
  assert.equal((await s.post(s.request())).status, 503)
  assert.equal(s.calls.includes('attach-service-origin'), false)
})

test('large files use a small authenticated declaration with no Storage client', async () => {
  const s = scenario()
  const response = await s.post(s.request())
  assert.equal(response.status, 200)
  assert.equal(response.headers.get('Cache-Control'), 'no-store')
  assert.equal(s.calls[1].name, 'issue_registered_draft_upload')
  assert.deepEqual(JSON.parse(JSON.stringify(s.calls[1].args)), {
    p_submission_id: declaration.submissionId, p_original_file_name: 'large.pdf',
    p_mime_type: 'application/pdf', p_size_bytes: declaration.sizeBytes,
  })
})
