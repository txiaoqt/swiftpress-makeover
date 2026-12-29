import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'

const file = 'app/guest/api/uploads/authorize/route.ts'
const source = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText
const submission = '00000000-0000-4000-8000-000000000001'
const path = 'walk-in/00000000-0000-4000-8000-000000000002/' + submission + '/3'

async function invoke(error, overrides = {}) {
  const calls = [], deadlines = [], signed = []
  const admin = {
    rpc(name, args) {
      calls.push({ name, args })
      if (name === 'get_guest_upload_context') return Promise.resolve({
        data: { can_upload_more: true, next_storage_object_name: path },
        error: overrides.contextError ?? null,
      })
      assert.equal(name, overrides.managed ? 'issue_guest_draft_upload' : 'admit_guest_draft_write')
      return { abortSignal(signal) {
        assert.ok(signal instanceof AbortSignal)
        return Promise.resolve({ error, data: error ? null : overrides.data ?? submission })
      } }
    },
    storage: { from(bucket) {
      assert.equal(bucket, 'order-files')
      return { async createSignedUploadUrl(object, options) {
        signed.push({ object, options })
        return { data: { token: 'unit-test-capability' }, error: null }
      } }
    } },
  }
  const loadedModule = { exports: {} }
  const mocks = {
    '@/web/edge/runtime.mjs': { PortalResponse: { json: (data, init) => Response.json(data, init) } },
    '../../../../../lib/auth/guest-session': { readGuestCredentials: async () => ({ sessionId: 'session', token: 'test-token' }) },
    '../../../../../lib/supabase/admin': { createAdminClient: () => admin },
    '../../../../../lib/files/managed-upload-server': { attachManagedUploadEndpoint: () => null },
  }
  vm.runInNewContext(source, {
    exports: loadedModule.exports, module: loadedModule, require: name => {
      assert.ok(name in mocks, 'Unexpected module ' + name)
      return mocks[name]
    },
    process: { env: { SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED: 'true',
      SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED: overrides.managed ? 'true' : 'false' } },
    AbortSignal: { timeout(ms) { deadlines.push(ms); return AbortSignal.timeout(ms) } },
  }, { filename: file })
  const response = await loadedModule.exports.POST(new Request('http://localhost/guest/api/uploads/authorize', {
    method: 'POST', body: JSON.stringify({ submissionId: submission,
      originalFileName: 'photo.png', mimeType: 'image/png', sizeBytes: 10491 }),
  }))
  return { status: response.status, body: await response.json(), calls, deadlines, signed }
}

for (const [code, status] of [['PT409', 409], ['55P03', 409], ['55000', 409], ['57014', 503], ['42501', 503]]) {
  test(`managed ${code} issues no capability and does not blindly retry`, async () => {
    const result = await invoke({ code }, { managed: true })
    assert.equal(result.status, status)
    assert.deepEqual(result.deadlines, [5000])
    assert.equal(result.calls.length, 2)
    assert.equal(result.calls[1].args.p_submission_id, submission)
    assert.equal(result.calls[1].args.p_size_bytes, 10491)
    assert.equal(result.calls[1].args.p_mime_type, 'image/png')
    assert.deepEqual(result.signed, [])
    assert.equal('ticket' in result.body, false)
    assert.equal('token' in result.body, false)
  })
}

for (const [code, status] of [['PT409', 409], ['55000', 409], ['57014', 503], ['42501', 503]]) {
  test(`${code} fails closed without issuing an upload capability`, async () => {
    const result = await invoke({ code })
    assert.equal(result.status, status)
    assert.deepEqual(result.deadlines, [5000])
    assert.deepEqual(result.signed, [])
    assert.equal(result.calls[1].args.p_object_path, path)
    assert.equal(result.calls[1].args.p_submission_id, submission)
    assert.equal('token' in result.body, false)
  })
}

test('valid admission signs only the authoritative path without overwrite', async () => {
  const result = await invoke(null)
  assert.equal(result.status, 200)
  assert.deepEqual(result.deadlines, [5000])
  assert.equal(result.signed.length, 1)
  assert.equal(result.signed[0].object, path)
  assert.equal(result.signed[0].options.upsert, false)
  assert.equal(result.body.path, path)
})

test('expired Guest is rejected before admission or signing', async () => {
  const result = await invoke(null, { contextError: { code: '28000' } })
  assert.equal(result.status, 401)
  assert.equal(result.calls.length, 1)
  assert.deepEqual(result.signed, [])
})

test('unconfirmed admission result cannot issue a capability', async () => {
  const result = await invoke(null, { data: {} })
  assert.equal(result.status, 503)
  assert.deepEqual(result.signed, [])
})
