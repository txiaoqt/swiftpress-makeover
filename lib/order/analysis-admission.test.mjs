import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

function load(path, dependencies) {
  const module = { exports: {} }
  new Function('exports', 'require', 'module', ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText)(module.exports, name => {
    if (name === 'server-only') return {}
    if (!Object.hasOwn(dependencies, name)) throw new Error(`Unexpected dependency: ${name}`)
    return dependencies[name]
  }, module)
  return module.exports
}
const submissionId = '00000000-0000-4000-8000-000000000001'
const fileId = '00000000-0000-4000-8000-000000000002'
const completedId = '00000000-0000-4000-8000-000000000003'
const analysisId = '00000000-0000-4000-8000-000000000004'

function scenario({ dispatched = false, staleError = null, admissionError = null, invalid = false, pendingRemoval = false,
  readError = null, authorize = true, lostReply = false, requeued = 0 } = {}) {
  const files = [
    { file_id: completedId, file_sequence: 1, original_file_name: 'old.pdf', validation_status: 'valid',
      analysis: { status: 'completed', total_pages: 1, pages: [] } },
    { file_id: fileId, file_sequence: 2, original_file_name: 'new.pdf', validation_status: invalid ? 'invalid' : 'valid', analysis: null },
  ]
  const events = [], diagnostics = []
  let authCalls = 0, queueCalls = 0, analysisCalls = 0, activeQueues = 0, maxQueues = 0
  const data = () => ({ submission_id: submissionId, service_code: 'colored_print', files: structuredClone(files) })
  const client = { rpc: async name => {
    events.push(name)
    if (name === 'get_registered_customer_upload_context') return { data: {
      pending_removals: pendingRemoval ? [{}] : [], service_code: 'colored_print',
      files: files.map(file => ({ id: file.file_id, validation_status: file.validation_status })),
    }, error: null }
    if (name === 'get_registered_customer_file_analysis_results') return { data: data(), error: readError }
    if (name === 'requeue_registered_customer_stale_colored_analyses') return { data: requeued, error: staleError }
    throw new Error(`Unexpected RPC: ${name}`)
  } }
  const admission = load('./analysis-admission.ts', {
    '../supabase/admin': { createAdminClient: () => ({ rpc: async (name, args) => {
      queueCalls++; activeQueues++; maxQueues = Math.max(maxQueues, activeQueues)
      events.push(name)
      try {
        await Promise.resolve()
        if (admissionError) return { data: null, error: admissionError }
        const file = files.find(file => file.file_id === args.p_file_id)
        file.analysis ??= { status: 'queued', total_pages: null, pages: [] }
        if (lostReply) throw new TypeError('lost reply after committed admission')
        return { data: analysisId, error: null }
      } finally { activeQueues-- }
    } }) },
    '../backend/rpc-failure': { reportRpcFailure: (name, error) => diagnostics.push([name, error?.code]) },
  })
  const parser = load('./registered-customer-analysis-results.ts', {})
  const actions = load('../../app/order/draft/[submissionId]/analysis-actions.ts', {
    '../../../../lib/auth/registered-customer': { requireRegisteredCustomer: async () => {
      authCalls++; if (!authorize) throw new Error('denied'); return { supabase: client, customerId: 'account-a' }
    } },
    '../../../../lib/order/registered-customer-analyzer-client': {
      analyzeRegisteredCustomerFile: async () => { analysisCalls++; events.push('analyzer'); return dispatched ? { available: true, dispatched: true } : { available: false } },
    },
    '../../../../lib/order/registered-customer-analysis-results': parser,
    '../../../../lib/order/registered-customer-submission': { normalizeRegisteredCustomerSubmissionId: value => value === submissionId ? value : null },
    '../../../../lib/order/registered-customer-upload-context': { parseRegisteredCustomerUploadContext: value => value },
    '../../../../lib/order/analysis-admission': admission,
    '../../../../lib/backend/read-recovery': { readWithRecovery: async (_name, read) => read() },
  })
  return { actions, files, events, admission, diagnostics,
    counts: () => ({ authCalls, queueCalls, analysisCalls, maxQueues }) }
}

test('confirmed single-file dispatch returns the authorized snapshot without a second results read', async () => {
  const h = scenario({ dispatched: true })
  h.files.shift()
  const response = await h.actions.proceedToRegisteredCustomerAnalysis(submissionId, 'account-a', fileId)
  assert.equal(response.status, 'ready')
  assert.equal(response.admittedContext.files[0].id, fileId)
  assert.equal(h.counts().queueCalls, 1)
  assert.equal(h.counts().analysisCalls, 1)
  assert.equal(h.events.filter(name => name === 'get_registered_customer_file_analysis_results').length, 1)
})

test('inline handoff admits only the same single valid idle document once', async () => {
  const h = scenario()
  const proceed = (id = fileId) => h.actions.proceedToRegisteredCustomerAnalysis(submissionId, 'account-a', id)
  assert.equal((await proceed()).status, 'blocked')
  h.files.shift()
  assert.equal((await proceed(completedId)).status, 'blocked')
  h.files[0].validation_status = 'pending'
  assert.equal((await proceed()).status, 'blocked')
  assert.equal(h.counts().queueCalls, 0)
  h.files[0].validation_status = 'valid'
  const admitted = await proceed()
  assert.equal(admitted.status, 'ready')
  assert.equal(admitted.admittedContext.files[0].id, fileId)
  assert.equal((await proceed()).status, 'blocked')
  assert.equal(h.counts().queueCalls, 1)
  assert.equal(h.counts().analysisCalls, 1)
})

test('validation handoff requires the same customer, valid result and ready analyzer', async () => {
  let status = 'valid', readiness = 'ready', validations = 0, admissions = 0
  const supabase = { rpc: async () => ({ error: null, data: {
    service_code: 'bw_print', pending_removals: [],
    files: [{ id: fileId, validation_status: validations ? status : 'pending' }],
  } }) }
  const actions = load('../../app/order/draft/[submissionId]/validation-actions.ts', {
    '../../../../lib/auth/registered-customer': { requireRegisteredCustomer: async () => ({ supabase, customerId: 'account-a' }) },
    '../../../../lib/backend/read-recovery': { readWithRecovery: async (_, read) => read() },
    '../../../../lib/order/registered-customer-upload-context': {
      parseRegisteredCustomerUploadContext: value => value, shouldRequestRegisteredCustomerFileValidation: () => true,
    },
    '../../../../lib/order/registered-customer-submission': { normalizeRegisteredCustomerSubmissionId: value => value },
    '../../../../lib/order/registered-customer-validator-client': {
      validateRegisteredCustomerFile: async () => { validations++; return { available: true, status } },
    },
    '../../../../lib/order/registered-customer-analyzer-client': { checkRegisteredCustomerAnalyzerReadiness: async () => readiness },
    './analysis-actions': { proceedToRegisteredCustomerAnalysis: async (...args) => {
      admissions++
      assert.deepEqual(args, [submissionId, 'account-a', fileId])
      return { status: 'ready' }
    } },
  })
  const validate = customer => {
    validations = 0
    return actions.requestRegisteredCustomerFileValidation(submissionId, fileId, customer)
  }
  assert.equal((await validate('account-b')).status, 'unavailable')
  assert.equal(validations, 0)
  assert.deepEqual((await validate(null)).validatedFiles, [{ id: fileId }])
  status = 'invalid'
  assert.equal((await validate('account-a')).status, 'invalid')
  status = 'valid'
  readiness = 'unavailable'
  assert.deepEqual((await validate('account-a')).validatedFiles, [{ id: fileId }])
  assert.equal(admissions, 0)
  readiness = 'ready'
  assert.deepEqual(await validate('account-a'), { status: 'valid', analysisAdmitted: true, admittedContext: undefined })
  assert.equal(admissions, 1)
})

test('a canceled stale check leaves the new file durably admitted and remains fail closed', async () => {
  const h = scenario({ staleError: { code: '57014' } })
  assert.deepEqual(await h.actions.proceedToRegisteredCustomerAnalysis(submissionId), { status: 'unavailable', reconciliationPending: true })
  assert.equal(h.files[1].analysis.status, 'queued')
  assert.equal(h.files[0].analysis.status, 'completed')
  assert.equal(h.counts().analysisCalls, 0)
  assert.equal(h.counts().authCalls, 1)
  assert.ok(h.events.indexOf('queue_registered_customer_file_analysis') < h.events.indexOf('requeue_registered_customer_stale_colored_analyses'))
})

test('unreachable analyzer retains admission, and return recovery never queues that identity twice', async () => {
  const h = scenario()
  assert.deepEqual(await h.actions.proceedToRegisteredCustomerAnalysis(submissionId), { status: 'ready' })
  assert.equal(h.files[1].analysis.status, 'queued')
  assert.equal(h.counts().queueCalls, 1)
  await h.actions.recoverRegisteredCustomerAnalysis(submissionId)
  assert.equal(h.counts().queueCalls, 1)
  assert.equal(h.counts().analysisCalls, 2)
  assert.equal(h.events.filter(name => name === 'requeue_registered_customer_stale_colored_analyses').length, 2)
})

test('lost admission response is reconciled through persisted state without replay', async () => {
  const h = scenario({ lostReply: true })
  assert.deepEqual(await h.actions.proceedToRegisteredCustomerAnalysis(submissionId), { status: 'unavailable' })
  assert.equal(h.counts().queueCalls, 1)
  assert.equal(h.files[1].analysis.status, 'queued')
  await h.actions.recoverRegisteredCustomerAnalysis(submissionId)
  assert.equal(h.counts().queueCalls, 1)
  assert.equal(h.counts().analysisCalls, 1)
})

test('failure before admission leaves no invented result and a later authorized recovery admits it', async () => {
  const h = scenario({ admissionError: { code: '57014' } })
  assert.deepEqual(await h.actions.proceedToRegisteredCustomerAnalysis(submissionId), { status: 'unavailable' })
  assert.equal(h.files[1].analysis, null)
  assert.equal(h.counts().queueCalls, 1)
  assert.equal(h.counts().analysisCalls, 0)
  const recovered = scenario()
  assert.equal(await recovered.actions.recoverRegisteredCustomerAnalysis(submissionId), true)
  assert.equal(recovered.files[1].analysis.status, 'queued')
})

test('foreign authority, invalid inputs/files, pending removal and failed reads never reach service admission', async () => {
  const denied = scenario({ authorize: false })
  await assert.rejects(denied.actions.proceedToRegisteredCustomerAnalysis(submissionId), /denied/)
  assert.equal(denied.counts().queueCalls, 0)
  for (const options of [{ invalid: true }, { pendingRemoval: true }, { readError: { code: '42501' } }]) {
    const h = scenario(options)
    assert.notEqual((await h.actions.proceedToRegisteredCustomerAnalysis(submissionId)).status, 'ready')
    assert.equal(h.counts().queueCalls, 0)
  }
  const h = scenario()
  assert.equal(await h.admission.admitAnalysisFiles('registered', ['bad']), false)
  assert.equal(await h.admission.admitAnalysisFiles('registered', [fileId, fileId]), false)
  assert.equal(h.counts().queueCalls, 0)
})

test('no-op stale reconciliation removes only its redundant middle result read', async () => {
  const h = scenario()
  await h.actions.proceedToRegisteredCustomerAnalysis(submissionId)
  assert.equal(h.counts().authCalls, 1)
  assert.equal(h.events.filter(name => name === 'get_registered_customer_file_analysis_results').length, 2)
  for (const requeued of [null, -1, '0', {}, 1.5]) {
    const malformed = scenario({ requeued })
    assert.equal((await malformed.actions.proceedToRegisteredCustomerAnalysis(submissionId)).status, 'unavailable')
    assert.equal(malformed.counts().analysisCalls, 0)
  }
})


test('a stale account action is rejected before draft reads, admission or analyzer access', async () => {
  const h = scenario()
  assert.deepEqual(await h.actions.proceedToRegisteredCustomerAnalysis(submissionId, 'account-b'), { status: 'unavailable' })
  assert.equal(await h.actions.recoverRegisteredCustomerAnalysis(submissionId, false, true, 'account-b'), undefined)
  assert.deepEqual(await h.actions.checkRegisteredCustomerAnalysisServiceReadiness('account-b'), { status: 'unavailable' })
  assert.deepEqual(h.events, [])
  assert.equal(h.counts().queueCalls, 0)
  assert.equal(h.counts().analysisCalls, 0)
})

test('the originating account can admit and recover its own analysis without duplicating identities', async () => {
  const h = scenario()
  assert.equal((await h.actions.proceedToRegisteredCustomerAnalysis(submissionId, 'account-a')).status, 'ready')
  await h.actions.recoverRegisteredCustomerAnalysis(submissionId, false, false, 'account-a')
  assert.equal(h.counts().queueCalls, 1)
})
