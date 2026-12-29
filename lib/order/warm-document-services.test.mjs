import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

test('draft warm-up is server-only, bounded, coalesced and never submits a file', async () => {
  const { outputText } = ts.transpileModule(readFileSync(new URL('./warm-document-services.ts', import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  })
  const requests = [], api = {}
  const env = {
    SWIFTPRESS_FILE_VALIDATOR_URL: 'https://validator.test.azurecontainerapps.io/',
    SWIFTPRESS_FILE_ANALYZER_URL: 'https://api.test.azurecontainerapps.io',
    SWIFTPRESS_VALIDATOR_SHARED_SECRET: 'test-validator',
    SWIFTPRESS_AFA_SHARED_SECRET: 'test-api',
  }
  let now = 1
  const send = async (url, options) => {
    requests.push([url.href, options])
    throw new Error('offline')
  }
  new Function('exports', 'require', 'process', 'fetch', 'Date', outputText)(
    api, id => assert.equal(id, 'server-only'), { env }, send, { now: () => now })
  assert.equal(api.warmDocumentServices(), undefined)
  api.warmDocumentServices()
  assert.deepEqual(requests.map(([url]) => url), [
    'https://validator.test.azurecontainerapps.io/readyz', 'https://api.test.azurecontainerapps.io/readyz',
  ])
  for (const [, options] of requests) {
    assert.equal(options.body, undefined)
    assert.equal(options.redirect, 'error')
    assert.ok(options.signal instanceof AbortSignal)
  }
  now += 46000
  env.SWIFTPRESS_FILE_VALIDATOR_URL = 'https://invalid.example'
  env.SWIFTPRESS_FILE_ANALYZER_URL = 'http://localhost:8001'
  api.warmDocumentServices()
  assert.equal(requests.length, 2)
  env.SWIFTPRESS_FILE_ANALYZER_URL = 'https://api.test.azurecontainerapps.io'
  now += 46000
  api.warmDocumentServices()
  assert.equal(requests.length, 3)
})
