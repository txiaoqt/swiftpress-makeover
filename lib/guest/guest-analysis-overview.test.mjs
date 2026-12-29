import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const require = createRequire(import.meta.url)
const ts = require('typescript')
function load(path, dependencies = {}) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  }).outputText, { exports, require: name => dependencies[name], AbortController, setTimeout, clearTimeout })
  return exports
}
const observation = load('./guest-analysis-observation.ts')
const unifiedState = load('../order/unified-order-state.ts')
const legacy = load('../order/registered-customer-analysis-results.ts')
const diagnostics = []
const overview = load('./guest-analysis-overview.ts', {
  'server-only': {}, '../order/registered-customer-analysis-results': legacy,
  '../supabase/admin': {}, './guest-analysis-observation': observation,
  './guest-rpc-diagnostic': { logGuestRpcDiagnostic: value => diagnostics.push(value) },
})
const submissionId = '00000000-0000-4000-8000-000000000101'
const fileId = '00000000-0000-4000-8000-000000000201'
const credentials = { sessionId: fileId, token: 'never-log-this-credential' }
function fixture(status = null) {
  return { submission_id: submissionId, service_code: 'bw_print', state: status ?? 'idle', files: [{
    file_id: fileId, file_sequence: 1, original_file_name: 'document.pdf', validation_status: 'valid',
    analysis: status ? { status, total_pages: status === 'completed' ? 2 : null } : null,
  }] }
}
function legacyFixture() {
  const { state, ...value } = fixture()
  void state
  return value
}

for (const status of [null, 'queued', 'processing', 'completed', 'failed']) {
  test(`strict overview accepts ${status ?? 'idle'} and returns only safe keys`, () => {
    const value = fixture(status)
    const parsed = overview.parseGuestAnalysisOverview(value)
    assert.equal(JSON.stringify(parsed), JSON.stringify(value))
    assert.doesNotMatch(JSON.stringify(parsed), /access_token|token_hash|storage|coverage|pages":\[|summary|engine|error_message/)
  })
}

test('aggregate precedence includes missing analysis and zero files', () => {
  const mixed = fixture('queued')
  const second = { ...mixed.files[0], file_id: '00000000-0000-4000-8000-000000000202', file_sequence: 2 }
  for (const [status, expected] of [['processing', 'processing'], ['failed', 'failed'], ['completed', 'queued'], [null, 'queued']]) {
    mixed.files = [fixture('queued').files[0], { ...second, analysis: status ? { status, total_pages: status === 'completed' ? 1 : null } : null }]
    mixed.state = expected
    assert.equal(overview.parseGuestAnalysisOverview(mixed)?.state, expected)
  }
  assert.equal(overview.parseGuestAnalysisOverview({ ...fixture(), files: [] })?.state, 'idle')
  assert.equal(overview.parseGuestAnalysisOverview({ ...fixture('completed'), files: [] }), null)
  mixed.files = [fixture('completed').files[0], { ...second, analysis: null }]
  mixed.state = 'idle'
  assert.equal(overview.parseGuestAnalysisOverview(mixed)?.state, 'idle')
})

const mutations = {
  'state mismatch': value => { value.state = 'processing' },
  'submission UUID': value => { value.submission_id = 'bad' },
  'file UUID': value => { value.files[0].file_id = 'bad' },
  'files missing': value => { delete value.files },
  'files not array': value => { value.files = {} },
  'null file': value => { value.files[0] = null },
  'service': value => { value.service_code = 'photo_print' },
  'state enum': value => { value.state = 'expired' },
  'zero sequence': value => { value.files[0].file_sequence = 0 },
  'fractional sequence': value => { value.files[0].file_sequence = 1.5 },
  'filename type': value => { value.files[0].original_file_name = 1 },
  'empty filename': value => { value.files[0].original_file_name = ' ' },
  'unsafe filename': value => { value.files[0].original_file_name = 'private/document.pdf' },
  'filename control': value => { value.files[0].original_file_name = 'x\n.pdf' },
  'validation status': value => { value.files[0].validation_status = 'unknown' },
  'analysis shape': value => { value.files[0].analysis = [] },
  'analysis enum': value => { value.files[0].analysis = { status: 'idle', total_pages: null } },
  'completed missing page count': value => { value.files[0].analysis = { status: 'completed', total_pages: null }; value.state = 'completed' },
  'completed fractional count': value => { value.files[0].analysis = { status: 'completed', total_pages: 1.5 }; value.state = 'completed' },
  'noncompleted count': value => { value.files[0].analysis = { status: 'queued', total_pages: 2 }; value.state = 'queued' },
  'invalid file analysis': value => { value.files[0].validation_status = 'invalid'; value.files[0].analysis = { status: 'queued', total_pages: null }; value.state = 'queued' },
  'top-level secret': value => { value.access_token = credentials.token },
  'file storage': value => { value.files[0].storage_path = 'private' },
  'analysis pages': value => { value.files[0].analysis = { status: 'queued', total_pages: null, pages: [] }; value.state = 'queued' },
  'duplicate file': value => { value.files.push({ ...value.files[0], file_sequence: 2 }) },
  'unordered sequence': value => { value.files.push({ ...value.files[0], file_id: submissionId, file_sequence: 1 }) },
}
for (const [name, mutate] of Object.entries(mutations)) {
  test(`rejects malformed ${name}`, () => {
    const value = fixture()
    mutate(value)
    assert.equal(overview.parseGuestAnalysisOverview(value), null)
  })
}

test('new DB uses one overview call with bound server credentials', async () => {
  const calls = []
  const result = await overview.readGuestAnalysisOverview(credentials, submissionId, { rpc: async (name, args) => {
    calls.push([name, args]); return { data: fixture(), error: null }
  } })
  assert.equal(result.results?.state, 'idle')
  assert.equal(result.errorCode, null)
  assert.deepEqual(calls.map(([name]) => name), ['get_guest_analysis_overview'])
  assert.equal(calls[0][1].p_access_token, credentials.token)
  assert.doesNotMatch(JSON.stringify(result), /never-log|access_token/)
})
for (const code of ['PGRST202', '42883']) {
  test(`old DB ${code} invokes one valid legacy conversion`, async () => {
    const calls = []
    const result = await overview.readGuestAnalysisOverview(credentials, submissionId, { rpc: async name => {
      calls.push(name)
      return name === 'get_guest_analysis_overview' ? { data: null, error: { code } } : { data: legacyFixture(), error: null }
    } })
    assert.equal(result.results?.state, 'idle')
    assert.deepEqual(calls, ['get_guest_analysis_overview', 'get_guest_file_analysis_results'])
  })
}
for (const code of ['57014', '42501', '55000', 'PT409', '28000', 'P0002', 'UNKNOWN']) {
  test(`${code} never falls back`, async () => {
    const calls = []
    const result = await overview.readGuestAnalysisOverview(credentials, submissionId, { rpc: async name => {
      calls.push(name); return { data: null, error: { code, message: credentials.token } }
    } })
    assert.equal(result.errorCode, code)
    assert.equal(result.results, null)
    assert.deepEqual(calls, ['get_guest_analysis_overview'])
  })
}

test('network, malformed present, identity mismatch and malformed fallback fail closed', async () => {
  for (const response of [null, {}, { ...fixture(), submission_id: fileId }]) {
    let calls = 0
    const result = await overview.readGuestAnalysisOverview(credentials, submissionId, { rpc: async () => {
      calls++; return { data: response, error: null }
    } })
    assert.equal(result.errorCode, 'INVALID_RESPONSE')
    assert.equal(calls, 1)
  }
  let calls = 0
  const network = await overview.readGuestAnalysisOverview(credentials, submissionId, { rpc: async () => {
    calls++; throw new Error(credentials.token)
  } })
  assert.equal(network.errorCode, 'NETWORK_ERROR')
  assert.equal(calls, 1)
  const badLegacy = await overview.readGuestAnalysisOverview(credentials, submissionId, { rpc: async name => name === 'get_guest_analysis_overview'
    ? { data: null, error: { code: 'PGRST202' } } : { data: {}, error: null } })
  assert.equal(badLegacy.errorCode, 'INVALID_RESPONSE')
  assert.doesNotMatch(JSON.stringify(diagnostics), /never-log-this-credential/)
})

test('current hot callers use shared overview without direct generic reads', () => {
  for (const path of ['../../app/guest/api/order/draft/[submissionId]/analysis-status/route.ts',
    '../../app/guest/order/draft/[submissionId]/analysis-actions.ts', '../../app/guest/order/draft/[submissionId]/analysis/page.tsx']) {
    const source = readFileSync(new URL(path, import.meta.url), 'utf8')
    assert.doesNotMatch(source, /get_guest_file_analysis_results/)
    assert.match(source, /readGuestAnalysisOverview/)
  }
  const page = readFileSync(new URL('../../app/guest/order/draft/[submissionId]/analysis/page.tsx', import.meta.url), 'utf8')
  for (const rpc of ['get_guest_bw_print_analysis_results', 'get_guest_colored_print_analysis_results']) {
    assert.equal(page.match(new RegExp(`rpc\\('${rpc}'`, 'g')).length, 1)
  }
  const client = readFileSync(new URL('../../app/guest/order/draft/[submissionId]/guest-file-upload.tsx', import.meta.url), 'utf8')
  assert.match(client, /if \(!response.ok\) throw new Error/)
  assert.match(client, /label=\{analysisState === 'processing' \? 'Analysis in progress' : 'Starting analysis'\}/)
})

test('status route preserves no-store, returns only state and file-set identity, and classifies failures', async () => {
  for (const [errorCode, status, body] of [[null, 200, { state: 'queued', fileSet: JSON.stringify([fileId]) }], ['28000', 401, { state: 'expired' }],
    ['P0002', 404, { state: 'idle' }], ['57014', 503, { status: 'unavailable' }], ['INVALID_RESPONSE', 503, { status: 'unavailable' }]]) {
    const route = load('../../app/guest/api/order/draft/[submissionId]/analysis-status/route.ts', {
      '@/web/edge/runtime.mjs': { PortalResponse: { json: (data, options) => ({ data, ...options }) } },
      '../../../../../../../lib/auth/guest-session': { readGuestCredentials: async () => credentials },
      '../../../../../../../lib/order/unified-order-state': unifiedState,
      '../../../../../../../lib/guest/guest-analysis-overview': { readGuestAnalysisOverview: async () => ({ results: errorCode ? null : fixture('queued'), errorCode }) },
    })
    const response = await route.GET(null, { params: Promise.resolve({ submissionId }) })
    assert.equal(response.status ?? 200, status)
    assert.equal(JSON.stringify(response.data), JSON.stringify(body))
    assert.equal(response.headers['Cache-Control'], 'private, no-store')
  }
})

test('Analysis page overview errors distinguish expiry, missing resource and operational failure', async () => {
  for (const [errorCode, expected] of [['28000', 'redirect:/guest/session-ended'], ['P0002', 'notFound'],
    ['57014', 'SwiftPress could not load the document analysis overview'], ['INVALID_RESPONSE', 'SwiftPress could not load the document analysis overview']]) {
    const page = load('../../app/guest/order/draft/[submissionId]/analysis/page.tsx', {
      'react/jsx-runtime': {}, '@/web/link': {}, '@/web/nav': {
        redirect: path => { throw new Error(`redirect:${path}`) }, notFound: () => { throw new Error('notFound') },
      },
      '../../../../../../lib/auth/guest-session': { readGuestCredentials: async () => credentials },
      '../../../../../../lib/supabase/admin': { createAdminClient: () => ({ rpc: () => { throw new Error('detail should not be read') } }) },
      '../../../../../../lib/guest/guest-analysis-overview': { readGuestAnalysisOverview: async () => ({ results: null, errorCode }) },
    })
    await assert.rejects(page.default({ params: Promise.resolve({ submissionId }) }), error => error.message === expected)
  }
})

for (const service of ['bw_print', 'colored_print', 'book_binding']) {
  test(`completed ${service} page reads detail only where required`, async () => {
    const calls = []
    const data = { ...fixture('completed'), service_code: service }
    const detailed = { submission_id: submissionId, service_code: service, files: [{ file_id: fileId,
      original_file_name: 'document.pdf', analysis: { pages: [] },
    }] }
    const page = load('../../app/guest/order/draft/[submissionId]/analysis/page.tsx', {
      'react/jsx-runtime': { jsx: (type, props) => ({ type, props }), jsxs: (type, props) => ({ type, props }) },
      '@/web/link': {}, '@/web/nav': { redirect: () => { throw new Error('unexpected redirect') }, notFound: () => { throw new Error('unexpected notFound') } },
      '../../../../../../lib/auth/guest-session': { readGuestCredentials: async () => credentials },
      '../../../../../../lib/supabase/admin': { createAdminClient: () => ({ rpc: async name => { calls.push(name); return { data: detailed, error: null } } }) },
      '../../../../../../lib/guest/guest-analysis-overview': { readGuestAnalysisOverview: async () => ({ results: data, errorCode: null }) },
      '../../../../../../lib/order/registered-customer-bw-print': { parseBwAnalysisResults: value => value },
      '../../../../../../lib/order/registered-customer-colored-print': { parseColoredAnalysisResults: value => value },
      '../../../../../../lib/guest/presentation': { guestServiceLabel: value => value },
      '../../../../../../lib/guest/guest-rpc-diagnostic': { logGuestRpcDiagnostic: () => {} },
      '../../../../canonical-preview': {}, '../../../../workflow-progress': {},
    })
    const rendered = await page.default({ params: Promise.resolve({ submissionId }) })
    assert.ok(rendered)
    assert.deepEqual(calls, service === 'book_binding' ? [] : [`get_guest_${service}_analysis_results`])
    assert.match(JSON.stringify(rendered), /document\.pdf/)
  })
}
