import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const source = readFileSync(
  new URL('./registered-customer-analyzer-client.ts', import.meta.url),
  'utf8',
)
const transpiled = ts.transpileModule(source, {
  compilerOptions: {
    module: ts.ModuleKind.CommonJS,
    target: ts.ScriptTarget.ES2022,
  },
}).outputText
const cjsModule = { exports: {} }
new Function('exports', 'require', 'module', transpiled)(
  cjsModule.exports,
  (specifier) => {
    if (specifier === 'server-only') return {}
    throw new Error(`Unexpected dependency: ${specifier}`)
  },
  cjsModule,
)

const { analyzeRegisteredCustomerFile } = cjsModule.exports
const fileId = '00000000-0000-0000-0000-000000000701'
const analysisId = '00000000-0000-0000-0000-000000000702'

test('durable 202 queued handoff is accepted without waiting for analysis', async () => {
  const originalFetch = globalThis.fetch
  const originalUrl = process.env.SWIFTPRESS_FILE_ANALYZER_URL
  const originalSecret = process.env.SWIFTPRESS_AFA_SHARED_SECRET
  let request
  process.env.SWIFTPRESS_FILE_ANALYZER_URL = 'http://analyzer.internal:8000'
  process.env.SWIFTPRESS_AFA_SHARED_SECRET = 'server-only-test-secret'
  globalThis.fetch = async (url, options) => {
    request = { url: String(url), options }
    return {
      status: 202,
      json: async () => ({
        file_id: fileId,
        analysis_id: analysisId,
        service_code: null,
        status: 'queued',
        retryable: false,
        message: 'Analysis is durably queued.',
      }),
    }
  }
  try {
    assert.deepEqual(await analyzeRegisteredCustomerFile(fileId), { available: true })
    assert.equal(request.url, 'http://analyzer.internal:8000/v1/analyze')
    assert.equal(JSON.parse(request.options.body).file_id, fileId)
  } finally {
    globalThis.fetch = originalFetch
    if (originalUrl === undefined) delete process.env.SWIFTPRESS_FILE_ANALYZER_URL
    else process.env.SWIFTPRESS_FILE_ANALYZER_URL = originalUrl
    if (originalSecret === undefined) delete process.env.SWIFTPRESS_AFA_SHARED_SECRET
    else process.env.SWIFTPRESS_AFA_SHARED_SECRET = originalSecret
  }
})

test('queued body is rejected unless the analyzer returns HTTP 202', async () => {
  const originalFetch = globalThis.fetch
  const originalUrl = process.env.SWIFTPRESS_FILE_ANALYZER_URL
  const originalSecret = process.env.SWIFTPRESS_AFA_SHARED_SECRET
  process.env.SWIFTPRESS_FILE_ANALYZER_URL = 'http://analyzer.internal:8000'
  process.env.SWIFTPRESS_AFA_SHARED_SECRET = 'server-only-test-secret'
  globalThis.fetch = async () => ({
    status: 200,
    json: async () => ({
      file_id: fileId,
      analysis_id: analysisId,
      service_code: null,
      status: 'queued',
      retryable: false,
      message: null,
    }),
  })
  try {
    assert.deepEqual(await analyzeRegisteredCustomerFile(fileId), { available: false })
  } finally {
    globalThis.fetch = originalFetch
    if (originalUrl === undefined) delete process.env.SWIFTPRESS_FILE_ANALYZER_URL
    else process.env.SWIFTPRESS_FILE_ANALYZER_URL = originalUrl
    if (originalSecret === undefined) delete process.env.SWIFTPRESS_AFA_SHARED_SECRET
    else process.env.SWIFTPRESS_AFA_SHARED_SECRET = originalSecret
  }
})
