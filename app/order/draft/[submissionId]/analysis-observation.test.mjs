import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

function loadObservationModule() {
  const source = readFileSync(
    new URL('../../../../lib/order/registered-customer-analysis-observation.ts', import.meta.url),
    'utf8',
  )
  const transpiled = ts.transpileModule(source, {
    compilerOptions: {
      module: ts.ModuleKind.CommonJS,
      target: ts.ScriptTarget.ES2022,
    },
  }).outputText
  const cjsModule = { exports: {} }
  new Function('exports', 'require', 'module', transpiled)(cjsModule.exports, () => ({}), cjsModule)
  return cjsModule.exports
}

function loadAnalysisCycleModule() {
  const source = readFileSync(
    new URL('../../../../lib/order/registered-customer-analysis-cycle.ts', import.meta.url),
    'utf8',
  )
  const transpiled = ts.transpileModule(source, {
    compilerOptions: {
      module: ts.ModuleKind.CommonJS,
      target: ts.ScriptTarget.ES2022,
    },
  }).outputText
  const cjsModule = { exports: {} }
  new Function('exports', 'require', 'module', transpiled)(cjsModule.exports, () => ({}), cjsModule)
  return cjsModule.exports
}

function results(...statuses) {
  return {
    submission_id: '00000000-0000-0000-0000-000000000001',
    service_code: 'colored_print',
    files: statuses.map((status, index) => ({
      file_id: `00000000-0000-0000-0000-00000000000${index + 2}`,
      file_sequence: index + 1,
      original_file_name: `file-${index + 1}.pdf`,
      validation_status: 'valid',
      analysis: status === null ? null : {
        status,
        total_pages: status === 'completed' ? 1 : null,
        pages: [],
      },
    })),
  }
}

const { registeredCustomerAnalysisObservationState } = loadObservationModule()
const {
  armRegisteredCustomerAnalysisCycle,
  consumeRegisteredCustomerAnalysisCycle,
  isRegisteredCustomerAnalysisCycleArmed,
} = loadAnalysisCycleModule()

test('authoritative aggregate distinguishes idle, queued, processing, completed, and failed', () => {
  assert.equal(registeredCustomerAnalysisObservationState(results(null)), 'idle')
  assert.equal(registeredCustomerAnalysisObservationState(results('queued')), 'queued')
  assert.equal(registeredCustomerAnalysisObservationState(results('processing')), 'processing')
  assert.equal(registeredCustomerAnalysisObservationState(results('completed')), 'completed')
  assert.equal(registeredCustomerAnalysisObservationState(results('failed')), 'failed')
})

test('multiple files redirect only after every required analysis completes', () => {
  assert.equal(registeredCustomerAnalysisObservationState(results('completed', null)), 'idle')
  assert.equal(registeredCustomerAnalysisObservationState(results('completed', 'queued')), 'queued')
  assert.equal(registeredCustomerAnalysisObservationState(results('completed', 'processing')), 'processing')
  assert.equal(registeredCustomerAnalysisObservationState(results('completed', 'failed')), 'failed')
  assert.equal(registeredCustomerAnalysisObservationState(results('completed', 'completed')), 'completed')
})

test('analysis redirect authority is scoped to one submission cycle and consumed once', () => {
  const values = new Map()
  const storage = {
    getItem: (key) => values.get(key) ?? null,
    setItem: (key, value) => values.set(key, value),
    removeItem: (key) => values.delete(key),
  }
  const firstSubmission = '00000000-0000-0000-0000-000000000001'
  const secondSubmission = '00000000-0000-0000-0000-000000000002'

  assert.equal(isRegisteredCustomerAnalysisCycleArmed(firstSubmission, storage), false)
  assert.equal(armRegisteredCustomerAnalysisCycle(firstSubmission, storage), true)
  assert.equal(isRegisteredCustomerAnalysisCycleArmed(firstSubmission, storage), true)
  assert.equal(isRegisteredCustomerAnalysisCycleArmed(secondSubmission, storage), false)

  consumeRegisteredCustomerAnalysisCycle(firstSubmission, storage)
  assert.equal(isRegisteredCustomerAnalysisCycleArmed(firstSubmission, storage), false)
  assert.equal(armRegisteredCustomerAnalysisCycle(firstSubmission, storage), true)
  assert.equal(isRegisteredCustomerAnalysisCycleArmed(firstSubmission, storage), true)
  assert.equal(armRegisteredCustomerAnalysisCycle('not-a-submission', storage), false)
})

test('upload observation is read-only, bounded, resumable, and uses the approved notices', () => {
  const upload = readFileSync(new URL('./registered-customer-file-upload.tsx', import.meta.url), 'utf8')
  assert.match(upload, /Analysis is starting…/)
  assert.match(upload, /border-teal-300 bg-teal-50/)
  assert.match(upload, /Analysis in progress…/)
  assert.match(upload, /border-emerald-300 bg-emerald-50/)
  assert.match(upload, /analysisObservationIntervalMs = 1_500/)
  assert.match(upload, /analysisObservationInFlightRef\.current/)
  assert.match(upload, /window\.clearTimeout\(observationTimer\)/)
  assert.match(upload, /get_registered_customer_file_analysis_results/)
  assert.match(upload, /proceedToRegisteredCustomerAnalysis/)
  assert.match(upload, /router\.replace/)
  assert.match(upload, /armRegisteredCustomerAnalysisCycle\(\s*context\.submission_id/)
  assert.match(upload, /isRegisteredCustomerAnalysisCycleArmed\(\s*context\.submission_id/)
  assert.match(upload, /consumeRegisteredCustomerAnalysisCycle\(\s*context\.submission_id/)
  assert.doesNotMatch(upload, /router\.push\(/)

  const observationBlock = upload.slice(upload.indexOf('async function observeAnalysis()'))
  assert.doesNotMatch(observationBlock, /proceedToRegisteredCustomerAnalysis\(/)
  const completedBlock = observationBlock.slice(
    observationBlock.indexOf("if (nextState === 'completed')"),
    observationBlock.indexOf("if (nextState === 'failed')"),
  )
  assert.match(
    completedBlock,
    /if\s*\(\s*![^)]+\)\s*\{[\s\S]*?return/,
  )
  assert.ok(
    completedBlock.indexOf('consumeRegisteredCustomerAnalysisCycle') <
      completedBlock.indexOf('router.replace'),
  )
  const failedBlock = observationBlock.slice(
    observationBlock.indexOf("if (nextState === 'failed')"),
    observationBlock.indexOf('setIsProceeding(true)'),
  )
  assert.match(failedBlock, /consumeRegisteredCustomerAnalysisCycle/)
  assert.doesNotMatch(failedBlock, /router\.replace/)
  assert.doesNotMatch(upload, /beforeunload|visibilitychange|pagehide/)
})

test('unfinished direct Analysis routes return to Upload while completed routes remain renderable', () => {
  const analysisPage = readFileSync(new URL('./analysis/page.tsx', import.meta.url), 'utf8')
  assert.match(analysisPage, /observationState === 'idle'/)
  assert.match(analysisPage, /observationState === 'queued'/)
  assert.match(analysisPage, /observationState === 'processing'/)
  assert.match(analysisPage, /redirect\(registeredCustomerDraftPath\(submissionId\)\)/)
  assert.match(analysisPage, /const allCompleted = results\.files\.length > 0/)
})
