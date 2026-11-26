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
  missingOverviewCode = null,
  malformedOverview = false,
  canonical = true,
  analyzerAvailable = true,
  pendingRemoval = false,
  credentialError = null,
  uploadService = { service_code: initial?.service_code ?? 'bw_print' },
} = {}) {
  let resultReads = 0
  const analyzerCalls = []
  const rpcCalls = []
  const admin = {
    rpc: async (name, args) => {
      rpcCalls.push([name, args])
      if (name === 'get_guest_upload_context') return {
        data: { ...uploadService, pending_removals: pendingRemoval ? [{ id: fileId }] : [] }, error: null,
      }
      if (name === 'validate_guest_access_token') return { data: {}, error: credentialError }
      if (name === 'get_guest_canonical_preview_artifact') {
        return canonical ? { data: { file_id: fileId }, error: null } : { data: null, error: { code: 'P0002' } }
      }
      if (name === 'get_guest_analysis_overview' && missingOverviewCode) return { data: null, error: { code: missingOverviewCode } }
      if (name === 'get_guest_analysis_overview' && malformedOverview) return { data: {}, error: null }
      resultReads++
      if (resultReads === 1 && initialError) return { data: null, error: initialError }
      return { data: resultReads === 1 ? initial : reconciled, error: null }
    },
  }
  function loadModule(relativePath, dependencies = {}) {
    const moduleExports = {}
    const moduleSource = readFileSync(new URL(relativePath, import.meta.url), 'utf8')
    vm.runInNewContext(ts.transpileModule(moduleSource, {
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
    }).outputText, { exports: moduleExports, require: (name) => dependencies[name], setTimeout, clearTimeout, AbortController })
    return moduleExports
  }
  const observation = loadModule('../../../../../lib/guest/guest-analysis-observation.ts')
  const legacyParser = loadModule('../../../../../lib/order/registered-customer-analysis-results.ts')
  const overview = loadModule('../../../../../lib/guest/guest-analysis-overview.ts', {
    'server-only': {},
    '../order/registered-customer-analysis-results': legacyParser,
    '../supabase/admin': { createAdminClient: () => admin },
    './guest-analysis-observation': observation,
    './guest-rpc-diagnostic': { logGuestRpcDiagnostic: () => {} },
  })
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
      '../../../../../lib/guest/guest-analysis-overview': overview,
      '../../../../../lib/supabase/admin': { createAdminClient: () => admin },
      '../../../../../lib/order/analysis-admission': { admitAnalysisFiles: async () => true },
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
    state: analysis?.status ?? 'idle',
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
    assert.equal(action.resultReads(), 0)
    assert.deepEqual(action.rpcCalls.map(([name]) => name), ['get_guest_upload_context'])
  })
}

test('missing or non-string upload service fails closed before overview reading', async () => {
  for (const uploadService of [{}, { service_code: null }, { service_code: 123 }]) {
    const action = loadAction({ initial: results(), uploadService })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'unavailable')
    assert.equal(action.resultReads(), 0)
    assert.equal(action.analyzerCalls.length, 0)
    assert.deepEqual(action.rpcCalls.map(([name]) => name), ['get_guest_upload_context'])
  }
})

test('upload context and overview service identities must remain consistent', async () => {
  const initialMismatch = loadAction({ initial: results(), uploadService: { service_code: 'colored_print' } })
  assert.equal((await initialMismatch.exports.proceedToGuestAnalysis(submissionId)).status, 'unavailable')
  assert.equal(initialMismatch.resultReads(), 1)
  assert.equal(initialMismatch.analyzerCalls.length, 0)
  const reconciledMismatch = loadAction({ initial: results(), reconciled: results('colored_print', 'valid', { status: 'queued', total_pages: null }) })
  assert.equal((await reconciledMismatch.exports.proceedToGuestAnalysis(submissionId)).status, 'unavailable')
  assert.equal(reconciledMismatch.resultReads(), 2)
})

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
    const queued = { status: 'queued', total_pages: null }
    const action = loadAction({ initial: results(service), reconciled: results(service, 'valid', queued) })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
    assert.deepEqual(action.analyzerCalls, [fileId])
    assert.equal(action.resultReads(), 2)
  })
}

test('completed analysis is preserved and active analysis is safely reconciled', async () => {
  const completed = { status: 'completed', total_pages: 1 }
  const preserved = loadAction({ initial: results('book_binding', 'valid', completed) })
  assert.equal((await preserved.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
  assert.equal(preserved.analyzerCalls.length, 0)
  for (const status of ['queued', 'processing']) {
    const active = { status, total_pages: null }
    const action = loadAction({ initial: results('bw_print', 'valid', active), reconciled: results('bw_print', 'valid', active) })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
    assert.deepEqual(action.analyzerCalls, [fileId])
  }
})

test('failed analysis is never restarted and action results expose no credential', async () => {
  const failed = { status: 'failed', total_pages: null }
  const action = loadAction({ initial: results('bw_print', 'valid', failed) })
  const result = await action.exports.proceedToGuestAnalysis(submissionId)
  assert.equal(result.status, 'failed')
  assert.equal(action.analyzerCalls.length, 0)
  assert.doesNotMatch(JSON.stringify(result), /test-token|access_token|cookie|secret/i)
})

function legacyResults(value) {
  const { state, ...legacy } = value
  void state
  return { ...legacy, files: legacy.files.map(file => ({ ...file,
    analysis: file.analysis ? { ...file.analysis, pages: [] } : null,
  })) }
}

test('normal Proceed uses overview twice and never calls the generic RPC', async () => {
  const action = loadAction({ initial: results('book_binding', 'valid', { status: 'completed', total_pages: 1 }) })
  assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
  assert.equal(action.rpcCalls.filter(([name]) => name === 'get_guest_analysis_overview').length, 2)
  assert.equal(action.rpcCalls.filter(([name]) => name === 'get_guest_file_analysis_results').length, 0)
})

test('a lost analyzer reply observes committed admission instead of abandoning the observer', async () => {
  const action = loadAction({ initial: results(), analyzerAvailable: false,
    reconciled: results('bw_print', 'valid', { status: 'queued', total_pages: null }) })
  assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
  assert.equal(action.resultReads(), 2)
  assert.equal(action.analyzerCalls.length, 1)
  const absent = loadAction({ initial: results(), analyzerAvailable: false })
  assert.equal((await absent.exports.proceedToGuestAnalysis(submissionId)).status, 'unavailable')
})

test('temporary credential validation failure never masquerades as session expiration', async () => {
  const unavailable = loadAction({ credentialError: { code: '57014' } })
  assert.equal((await unavailable.exports.checkGuestAnalysisServiceReadiness()).status, 'unavailable')
  const expired = loadAction({ credentialError: { code: '28000' } })
  assert.equal((await expired.exports.checkGuestAnalysisServiceReadiness()).status, 'expired')
})

for (const code of ['PGRST202', '42883']) {
  test(`Proceed with old DB falls back only for ${code}`, async () => {
    const action = loadAction({ missingOverviewCode: code,
      initial: legacyResults(results('book_binding', 'valid', { status: 'completed', total_pages: 1 })),
    })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'ready')
    assert.equal(action.rpcCalls.filter(([name]) => name === 'get_guest_analysis_overview').length, 2)
    assert.equal(action.rpcCalls.filter(([name]) => name === 'get_guest_file_analysis_results').length, 2)
  })
}

test('57014 and malformed present overview never use expensive fallback', async () => {
  for (const options of [{ initialError: { code: '57014' } }, { malformedOverview: true }]) {
    const action = loadAction({ initial: results(), ...options })
    assert.equal((await action.exports.proceedToGuestAnalysis(submissionId)).status, 'unavailable')
    assert.equal(action.rpcCalls.filter(([name]) => name === 'get_guest_file_analysis_results').length, 0)
    assert.equal(action.analyzerCalls.length, 0)
  }
})

for (const status of [null, 'queued', 'processing', 'completed', 'failed']) {
  test(`Guest return/one-shot recovery respects persisted analysis state: ${status}`, async () => {
    const initial = results('bw_print', 'valid', status === null ? null : {
      status, total_pages: status === 'completed' ? 1 : null,
    })
    const returned = loadAction({ initial })
    await returned.exports.recoverGuestAnalysis(submissionId)
    assert.equal(returned.analyzerCalls.length, status === null || status === 'queued' || status === 'processing' ? 1 : 0)
    const retry = loadAction({ initial })
    await retry.exports.recoverGuestAnalysis(submissionId, true)
    assert.equal(retry.analyzerCalls.length, status === 'queued' ? 1 : 0)
  })
}
