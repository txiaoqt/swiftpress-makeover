import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const require = createRequire(import.meta.url)
const ts = require('typescript')
const root = new URL('../../', import.meta.url)
const routeSource = readFileSync(new URL('app/guest/api/uploads/remove/route.ts', root), 'utf8')
const uploadSource = readFileSync(new URL('app/guest/order/draft/[submissionId]/guest-file-upload.tsx', root), 'utf8')
const submission = '00000000-0000-4000-8000-000000000101'
const file = '00000000-0000-4000-8000-000000000201'
const sessionId = '00000000-0000-4000-8000-000000000301'
const path = `walk-in/${sessionId}/${submission}/1`

function route({ credentials = { sessionId, token: 'secret-cookie-token' }, result = 'removed' } = {}) {
  const calls = []
  const exports = {}
  const js = ts.transpileModule(routeSource, { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022,
  } }).outputText
  vm.runInNewContext(js, { exports, Response, require: (name) => {
    if (name === '@/web/edge/runtime.mjs') return { PortalResponse: { json: (body, init) => Response.json(body, init) } }
    if (name === '../../../../../lib/auth/guest-session') return {
      readGuestCredentials: async () => credentials,
    }
    if (name === '../../../../../lib/order/customer-draft-file-removal') return {
      removeCustomerDraftFile: async (...args) => { calls.push(['file', ...args]); return result },
      cleanupGuestStagedUpload: async (...args) => { calls.push(['stage', ...args]); return result },
    }
    return undefined
  } })
  return { POST: exports.POST, calls }
}

function request(body) {
  return new Request('http://localhost/guest/api/uploads/remove', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })
}

test('Guest removal route derives token from HTTP-only server cookie and returns narrow status', async () => {
  const { POST, calls } = route()
  const response = await POST(request({ submissionId: submission, fileId: file,
    sessionId: '00000000-0000-4000-8000-000000000999', token: 'injected' }))
  assert.equal(response.status, 200)
  assert.equal(response.headers.get('cache-control'), 'private, no-store')
  assert.equal(calls[0][1].sessionId, sessionId)
  assert.equal(calls[0][1].token, 'secret-cookie-token')
  assert.deepEqual(await response.json(), { status: 'removed' })
  assert.doesNotMatch(routeSource, /localStorage|sessionStorage/)
})

test('staged cancellation passes the path only to protected orchestration', async () => {
  const { POST, calls } = route({ result: 'protected' })
  const response = await POST(request({ submissionId: submission, path }))
  assert.equal(response.status, 409)
  assert.equal(calls[0][0], 'stage')
  assert.equal(calls[0][4], true)
  assert.deepEqual(await response.json(), { status: 'protected' })
})

test('expired Guest cookie rejects removal before protected calls', async () => {
  const { POST, calls } = route({ credentials: null })
  const response = await POST(request({ submissionId: submission, fileId: file }))
  assert.equal(response.status, 401)
  assert.equal(calls.length, 0)
})

test('Guest UI retains protected removal and guarded automatic AFA admission', () => {
  assert.match(uploadSource, /\/guest\/api\/uploads\/remove/)
  assert.match(uploadSource, /Cancel upload/)
  assert.match(uploadSource, /Retry removal/)
  assert.match(uploadSource, /Remove this file\?/)
  assert.match(uploadSource, /proceedToGuestAnalysis\(context\.submission_id\)/)
  assert.match(uploadSource, /claimUnifiedAnalysis\(window\.sessionStorage, key\)/)
  assert.match(uploadSource, /unifiedAnalysisAttemptKey\('guest', context\.submission_id, serviceCode, unifiedFileSetKey\(context\.files\)\)/)
  assert.doesNotMatch(uploadSource, /queue_guest_file_analysis|localStorage|p_access_token|guestTokenCookieName/)
})
