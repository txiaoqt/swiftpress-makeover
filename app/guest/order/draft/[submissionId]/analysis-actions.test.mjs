import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const require = createRequire(import.meta.url)
const ts = require('typescript')
const source = readFileSync(new URL('./analysis-actions.ts', import.meta.url), 'utf8')
const submissionId = '00000000-0000-4000-8000-000000000101'
const fileId = '00000000-0000-4000-8000-000000000201'
const credentials = { sessionId: '00000000-0000-4000-8000-000000000301', token: 'test-token-never-returned' }

function loadAction({
  credentialValue = credentials,
  initial,
  reconciled = initial,
  initialError = null,
  canonical = true,
  analyzerAvailable = true,
  pendingRemoval = false,
} = {}) {
  let resultReads = 0
  const analyzerCalls = []
  const rpcCalls = []
  const admin = {
    rpc: async (name, args) => {
      rpcCalls.push([name, args])
      if (name === 'get_guest_upload_context') return {
        data: { pending_removals: pendingRemoval ? [{ id: fileId }] : [] }, error: null,
      }
      if (name === 'validate_guest_access_token') return { data: {}, error: null }
      if (name === 'get_guest_canonical_preview_artifact') {
        return canonical ? { data: { file_id: fileId }, error: null } : { data: null, error: { code: 'P0002' } }
      }
      resultReads++
      if (resultReads === 1 && initialError) return { data: null, error: initialError }
      return { data: resultReads === 1 ? initial : reconciled, error: null }
    },
  }
  const exports = {}
  const compiled = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText
  vm.runInNewContext(compiled, {
    exports,
    require: (name) => ({
      '../../../../../lib/auth/guest-session': { readGuestCredentials: async () => credentialValue },
      '../../../../../lib/order/registered-customer-analyzer-client': {
        checkRegisteredCustomerAnalyzerReadiness: async () => 'ready',
        analyzeRegisteredCustomerFile: async (id) => {
          analyzerCalls.push(id)
          return { available: analyzerAvailable }
        },
      },
      '../../../../../lib/order/registered-customer-analysis-results': {
        parseRegisteredCustomerAnalysisResults: (value) => value,
      },
      '../../../../../lib/supabase/admin': { createAdminClient: () => admin },
    })[name],
  })
  return { exports, analyzerCalls, rpcCalls, resultReads: () => resultReads }
}

test('pending Guest removal blocks AFA before analysis starts', async () => {
  const action = loadAction({ initial: results(), pendingRemoval: true })
  assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'blocked')
  assert.equal(action.analyzerCalls.length, 0)
  assert.equal(action.resultReads(), 0)
})

function results(service = 'bw_print', validation = 'valid', analysis = null) {
  return {
    submission_id: submissionId,
    service_code: service,
    files: [{ file_id: fileId, file_sequence: 1, original_file_name: 'redacted', validation_status: validation, analysis }],
  }
}

test('malformed IDs and missing or expired credentials fail closed', async () => {
  const malformed = loadAction({ initial: results() })
  assert.equal((await malformed.exports.proceedToGuestAnalysis('bad')).status, 'unavailable')
  assert.equal(malformed.rpcCalls.length, 0)
  const missing = loadAction({ credentialValue: null, initial: results() })
  assert.equal((await missing.exports.proceedToGuestAnalysis(submissionId)).status, 'expired')
  const expired = loadAction({ initial: results(), initialError: { code: '28000' } })
  assert.equal((await expired.exports.proceedToGuestAnalysis(submissionId)).status, 'expired')
})

for (const service of ['unknown', 'photo_print', 'tarpaulin_printing']) {
  test(`${service} cannot enter Guest AFA`, async () => {
    const action = loadAction({ initial: results(service) })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'blocked')
    assert.equal(action.analyzerCalls.length, 0)
  })
}

test('zero, pending, invalid, and noncanonical files are blocked', async () => {
  const zero = loadAction({ initial: { ...results(), files: [] } })
  assert.equal((await zero.exports.proceedToGuestAnalysis(submissionId)).status, 'blocked')
  for (const validation of ['pending', 'invalid']) {
    const action = loadAction({ initial: results('bw_print', validation) })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'blocked')
    assert.equal(action.analyzerCalls.length, 0)
  }
  const noncanonical = loadAction({ initial: results(), canonical: false })
  assert.equal((await noncanonical.exports.proceedToGuestAnalysis(submissionId)).status, 'blocked')
  assert.equal(noncanonical.analyzerCalls.length, 0)
})

for (const service of ['bw_print', 'colored_print', 'book_binding']) {
  test(`valid ${service} starts only its eligible file and rereads authority`, async () => {
    const queued = { status: 'queued', total_pages: null, pages: [] }
    const action = loadAction({ initial: results(service), reconciled: results(service, 'valid', queued) })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
    assert.deepEqual(action.analyzerCalls, [fileId])
    assert.equal(action.resultReads(), 2)
  })
}

test('completed analysis is preserved and active analysis is safely reconciled', async () => {
  const completed = { status: 'completed', total_pages: 1, pages: [] }
  const preserved = loadAction({ initial: results('book_binding', 'valid', completed) })
  assert.equal((await preserved.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
  assert.equal(preserved.analyzerCalls.length, 0)
  for (const status of ['queued', 'processing']) {
    const active = { status, total_pages: null, pages: [] }
    const action = loadAction({ initial: results('bw_print', 'valid', active), reconciled: results('bw_print', 'valid', active) })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
    assert.deepEqual(action.analyzerCalls, [fileId])
  }
})

test('failed analysis is never restarted and action results expose no credential', async () => {
  const failed = { status: 'failed', total_pages: null, pages: [] }
  const action = loadAction({ initial: results('bw_print', 'valid', failed) })
  const result = await action.exports.proceedToGuestAnalysis(submissionId)
  assert.equal(result.status, 'failed')
  assert.equal(action.analyzerCalls.length, 0)
  assert.doesNotMatch(JSON.stringify(result), /test-token|access_token|cookie|secret/i)
})
