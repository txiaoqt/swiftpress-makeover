import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'
const ts = createRequire(import.meta.url)('typescript')
const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
const fixture = () => ({ protocol: 1, attempt_id: id(1), ticket: 'a'.repeat(64),
  path: `registered/${id(2)}/${id(3)}/1/${id(1)}`, size_bytes: 7, mime_type: 'application/pdf',
  upload_url: `https://validator.example/v1/draft-uploads/${id(1)}` })
function load(fetch) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./managed-upload.ts', import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, URL, fetch, AbortSignal })
  return exports
}
test('strict admission binds attempt, physical identity and requested submission', () => {
  const api = load()
  assert.ok(api.parseManagedUpload(fixture(), id(3)))
  for (const mutate of [
    (v) => { v.path = v.path.replace(id(1), id(4)) },
    (v) => { v.path += '/extra' },
    (v) => { v.ticket = 'short' },
    (v) => { v.upload_url = `https://evil.example/?token=${v.ticket}` },
    (v) => { v.upload_url = `https://key@validator.example/v1/draft-uploads/${id(1)}` },
    (v) => { v.service_role_key = 'unexpected' },
    (v) => { v.path = v.path.replace(id(3), id(5)) },
  ]) { const value = fixture(); mutate(value); assert.equal(api.parseManagedUpload(value, id(3)), null) }
})
test('file body goes once to the service, without cookies or redirect following', async () => {
  const calls = []
  const api = load(async (url, init) => {
    calls.push([url, init])
    return { ok: true, json: async () => ({ protocol: 1, attempt_id: id(1), status: 'accepted' }) }
  })
  const file = new File(['content'], 'test.pdf', { type: 'application/pdf' })
  await api.uploadManagedFile(fixture(), file)
  assert.equal(calls.length, 1)
  assert.equal(calls[0][0], fixture().upload_url)
  assert.equal(calls[0][1].body, file)
  assert.equal(calls[0][1].credentials, 'omit')
  assert.equal(calls[0][1].redirect, 'error')
  assert.equal(calls[0][1].headers.Authorization, `Bearer ${fixture().ticket}`)
})
test('network uncertainty does not repeat the same physical attempt', async () => {
  let calls = 0
  const api = load(async () => { calls++; throw new Error('accepted response lost') })
  await assert.rejects(api.uploadManagedFile(fixture(), new File(['content'], 'test.pdf', { type: 'application/pdf' })))
  assert.equal(calls, 1)
})
test('changed file size is rejected before sending any bytes', async () => {
  let calls = 0
  const api = load(async () => { calls++ })
  await assert.rejects(api.uploadManagedFile(fixture(), new File(['wrong size'], 'test.pdf', { type: 'application/pdf' })))
  assert.equal(calls, 0)
})
