import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import vm from 'node:vm'
import ts from 'typescript'

const session = '00000000-0000-4000-8000-000000243020'
const submission = '00000000-0000-4000-8000-000000243201'
const attempt = '00000000-0000-4000-8000-000000243030'
const file = '00000000-0000-4000-8000-000000243040'
const path = `walk-in/${session}/${submission}/1`
function setup({ enabled = true, credentials = true, error = null, recovered = true } = {}) {
  const calls = [], exports = {}
  class PortalResponse extends Response {
    static json(data, init) { return new PortalResponse(JSON.stringify(data), init) }
  }
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./route.ts', import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, {
    exports, AbortSignal, process: { env: { SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED: String(enabled) } },
    fetch() { throw new Error('External network forbidden') },
    require(name) {
      if (name === '@/web/edge/runtime.mjs') return { PortalResponse }
      if (name.endsWith('auth/guest-session')) return { readGuestCredentials: async () => credentials ? { sessionId: session, token: 'synthetic' } : null }
      if (name.endsWith('guest/file-processing')) return { processGuestFile: async () => { calls.push('process'); return { status: 'valid' } } }
      if (name.endsWith('order/customer-draft-file-removal')) return { cleanupGuestStagedUpload: async () => { calls.push('cleanup'); return 'unresolved' } }
      if (name.endsWith('supabase/admin')) return { createAdminClient: () => ({
        storage: { from() { throw new Error('No Storage operation allowed') } },
        rpc(name, args) {
          calls.push({ name, args })
          let data
          if (name === 'get_guest_upload_context') data = { submission_id: submission, next_file_sequence: 1, next_storage_object_name: path, can_upload_more: true }
          else if (name === 'register_guest_staged_file') data = file
          else if (name === 'cancel_managed_guest_upload') data = true
          else data = { file_id: recovered ? file : null, submission_id: submission }
          const result = { data, error }
          return Object.assign(Promise.resolve(result), { abortSignal: async () => result })
        },
      }) }
      throw new Error(`Unexpected dependency: ${name}`)
    },
  })
  return { calls, post: body => exports.POST(new Request('https://qa.invalid/guest/api/uploads/register', {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  })) }
}
test('exclusive mode rejects legacy path before RPC, processing or cleanup', async () => {
  const s = setup(); const r = await s.post({ path, originalFileName: 'synthetic.pdf' })
  assert.equal(r.status, 409); assert.equal(r.headers.get('Cache-Control'), 'no-store'); assert.deepEqual(s.calls, [])
})
test('disabled mode preserves legacy context, registration and processing', async () => {
  const s = setup({ enabled: false }); assert.equal((await s.post({ path, originalFileName: 'synthetic.pdf' })).status, 200)
  assert.deepEqual(s.calls.map(c => typeof c === 'string' ? c : c.name), ['get_guest_upload_context', 'register_guest_staged_file', 'process'])
})
test('managed attempt registration remains available', async () => {
  const s = setup(); assert.equal((await s.post({ attemptId: attempt })).status, 200)
  assert.equal(s.calls[0].name, 'register_managed_guest_draft_file'); assert.equal(s.calls[1], 'process')
})
test('managed recovery remains available', async () => {
  const s = setup(); assert.equal((await s.post({ recover: true, submissionId: submission })).status, 200)
  assert.equal(s.calls[0].name, 'recover_managed_guest_draft_upload'); assert.equal(s.calls[1], 'process')
})
test('empty managed recovery does not process or fall back', async () => {
  const s = setup({ recovered: false }); const r = await s.post({ recover: true, submissionId: submission })
  assert.equal(r.status, 200); assert.deepEqual(await r.json(), { recovered: false }); assert.equal(s.calls.length, 1)
})
test('managed cancellation remains available without cleanup', async () => {
  const s = setup(); assert.equal((await s.post({ cancelAttemptId: attempt })).status, 200)
  assert.equal(s.calls[0].name, 'cancel_managed_guest_upload'); assert.equal(s.calls.length, 1)
})
test('managed registration uncertainty fails closed without legacy fallback or cleanup', async () => {
  const s = setup({ error: { code: '55000' } }); assert.equal((await s.post({ attemptId: attempt })).status, 503)
  assert.equal(s.calls.length, 1); assert.equal(s.calls[0].name, 'register_managed_guest_draft_file')
})
test('disabled managed route rejects attempt instead of accepting it as legacy', async () => {
  const s = setup({ enabled: false }); assert.equal((await s.post({ attemptId: attempt })).status, 409); assert.deepEqual(s.calls, [])
})
test('Guest credentials remain mandatory before either mode', async () => {
  for (const enabled of [true, false]) {
    const s = setup({ credentials: false, enabled }); assert.equal((await s.post({ path, originalFileName: 'synthetic.pdf' })).status, 401); assert.deepEqual(s.calls, [])
  }
})
