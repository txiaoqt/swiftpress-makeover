import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

function loadCommonJs(file, requireModule = () => {
  throw new Error('Unexpected dependency')
}, admit = async () => true) {
  const source = readFileSync(file, 'utf8')
  const transpiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
  const cjsModule = { exports: {} }
  new Function('exports', 'require', 'module', transpiled)(cjsModule.exports, name => {
    if (name.endsWith('/lib/order/analysis-admission')) return { admitAnalysisFiles: admit }
    if (name.endsWith('/lib/backend/read-recovery')) return { readWithRecovery: async (_name, read) => read() }
    return requireModule(name)
  }, cjsModule)
  return cjsModule.exports
}

const submissionId = '00000000-0000-0000-0000-000000000001'
const fileId = '00000000-0000-0000-0000-000000000002'

function loadActionForPayload(payload, { readError = null, reconciledPayload = payload, pendingRemoval = false, admit, requeueError = null } = {}) {
  const rpcCalls = []
  let analyzerCalls = 0
  let resultReads = 0
  const supabase = {
    rpc: async (name, args) => {
      rpcCalls.push({ name, args })
      if (name === 'get_registered_customer_upload_context') {
        return { data: { pending_removals: pendingRemoval ? [{ id: fileId }] : [] }, error: null }
      }
      if (name === 'get_registered_customer_file_analysis_results') {
        resultReads += 1
        return { data: resultReads === 1 ? payload : reconciledPayload, error: readError }
      }
      if (name === 'requeue_registered_customer_stale_colored_analyses') {
        return { data: 0, error: requeueError }
      }
      throw new Error(`Unexpected RPC: ${name}`)
    },
  }
  const parser = loadCommonJs(
    new URL('../../../../lib/order/registered-customer-analysis-results.ts', import.meta.url),
  )
  const action = loadCommonJs(
    new URL('./analysis-actions.ts', import.meta.url),
    (specifier) => {
      if (specifier.endsWith('/lib/auth/registered-customer')) {
        return { requireRegisteredCustomer: async () => ({ supabase }) }
      }
      if (specifier.endsWith('/lib/order/registered-customer-analyzer-client')) {
        return {
          analyzeRegisteredCustomerFile: async () => {
            analyzerCalls += 1
            return { available: false }
          },
          checkRegisteredCustomerAnalyzerReadiness: async () => 'ready',
        }
      }
      if (specifier.endsWith('/lib/order/registered-customer-analysis-results')) {
        return parser
      }
      if (specifier.endsWith('/lib/order/registered-customer-submission')) {
        return { normalizeRegisteredCustomerSubmissionId: (value) => value === submissionId ? value : null }
      }
      if (specifier.endsWith('/lib/order/registered-customer-upload-context')) {
        return { parseRegisteredCustomerUploadContext: (value) => value }
      }
      throw new Error(`Unexpected dependency: ${specifier}`)
    }, admit,
  )
  return {
    action,
    rpcCalls,
    getAnalyzerCalls: () => analyzerCalls,
  }
}

for (const requeueError of [null, { code: '57014' }]) {
  test(`queued-only Colored reconciliation cannot admit a missing sibling or dispatch a processing identity: ${requeueError?.code ?? 'success'}`, async () => {
    let admissions = 0
    const payload = { submission_id: submissionId, service_code: 'colored_print', files: ['completed', 'processing', null, 'queued'].map((status, i) => ({
      file_id: `00000000-0000-0000-0000-${String(i + 2).padStart(12, '0')}`, file_sequence: i + 1, original_file_name: `synthetic-${i}.pdf`, validation_status: 'valid',
      analysis: status === null ? null : { status, total_pages: status === 'completed' ? 1 : null, pages: [] },
    })) }
    const { action, rpcCalls, getAnalyzerCalls } = loadActionForPayload(payload, { admit: async () => { admissions++; return true }, requeueError })
    const result = await action.recoverRegisteredCustomerAnalysis(submissionId, true)
    assert.equal(admissions, 0)
    assert.equal(getAnalyzerCalls(), requeueError ? 0 : 1)
    assert.deepEqual(rpcCalls.map(call => call.name), ['get_registered_customer_upload_context', 'get_registered_customer_file_analysis_results', 'requeue_registered_customer_stale_colored_analyses'])
    assert.equal(payload.files[1].analysis.status, 'processing')
    assert.equal(payload.files[2].analysis, null)
    if (requeueError) assert.deepEqual(result, { reconciliationPending: true })
  })
}

test('an outstanding reconciliation hint cannot bypass the pending-removal gate', async () => {
  const { action, rpcCalls } = loadActionForPayload(null, { pendingRemoval: true })
  await action.recoverRegisteredCustomerAnalysis(submissionId, true, true)
  assert.deepEqual(rpcCalls.map(call => call.name), ['get_registered_customer_upload_context'])
})

test('pending removal blocks Registered analysis before analyzer admission', async () => {
  const payload = { submission_id: submissionId, service_code: 'bw_print', files: [{ file_id: fileId, validation_status: 'valid', analysis: null }] }
  const { action, getAnalyzerCalls } = loadActionForPayload(payload, { pendingRemoval: true })
  assert.deepEqual(await action.proceedToRegisteredCustomerAnalysis(submissionId), { status: 'blocked' })
  assert.equal(getAnalyzerCalls(), 0)
})

test('post-analyzer reconciliation blocks Proceed when the last file was removed', async () => {
  const payload = {
    submission_id: submissionId,
    service_code: 'colored_print',
    files: [{
      file_id: fileId,
      file_sequence: 1,
      original_file_name: 'document.pdf',
      validation_status: 'valid',
      analysis: { status: 'queued', total_pages: null, pages: [] },
    }],
  }
  const { action, getAnalyzerCalls } = loadActionForPayload(payload, {
    reconciledPayload: { ...payload, files: [] },
  })

  assert.deepEqual(await action.proceedToRegisteredCustomerAnalysis(submissionId), { status: 'blocked' })
  assert.equal(getAnalyzerCalls(), 1)
})

for (const status of ['queued', 'processing', 'failed']) {
  test(`${status} authoritative analysis state is durably accepted for observation`, async () => {
    const payload = {
      submission_id: submissionId,
      service_code: 'colored_print',
      files: [{
        file_id: fileId,
        file_sequence: 1,
        original_file_name: 'synthetic-document.pdf',
        validation_status: 'valid',
        analysis: {
          status,
          total_pages: null,
          pages: [],
        },
      }],
    }
    const originalPayload = structuredClone(payload)
    const { action, rpcCalls, getAnalyzerCalls } = loadActionForPayload(payload)

    const result = await action.proceedToRegisteredCustomerAnalysis(submissionId)

    assert.deepEqual(result, { status: 'ready' })
    assert.equal(getAnalyzerCalls(), status === 'failed' ? 0 : 1)
    assert.equal(
      rpcCalls.filter(({ name }) => name === 'requeue_registered_customer_stale_colored_analyses').length,
      0,
    )
    assert.deepEqual(payload, originalPayload)
  })
}

test('authoritative result-read failure remains unavailable', async () => {
  const { action, getAnalyzerCalls } = loadActionForPayload(null, {
    readError: { code: '08006' },
  })

  const result = await action.proceedToRegisteredCustomerAnalysis(submissionId)

  assert.deepEqual(result, { status: 'unavailable' })
  assert.equal(getAnalyzerCalls(), 0)
})

test('completed Colored draft with a scanned non-tier page reaches ready without analyzer work', async () => {
  const payload = {
    submission_id: submissionId,
    service_code: 'colored_print',
    files: [{
      file_id: fileId,
      file_sequence: 1,
      original_file_name: 'synthetic-scan.pdf',
      validation_status: 'valid',
      analysis: {
        status: 'completed',
        total_pages: 1,
        pages: [{
          page_number: 1,
          tier_code_snapshot: null,
          tier_name_snapshot: null,
          has_graphic: true,
          black_coverage_pct: 8,
          colored_coverage_pct: 22,
        }],
      },
    }],
  }
  const rpcCalls = []
  let analyzerCalls = 0
  const supabase = {
    rpc: async (name, args) => {
      rpcCalls.push({ name, args })
      if (name === 'get_registered_customer_upload_context') {
        return { data: { pending_removals: [] }, error: null }
      }
      if (name === 'get_registered_customer_file_analysis_results') {
        return { data: payload, error: null }
      }
      if (name === 'requeue_registered_customer_stale_colored_analyses') {
        return { data: 0, error: null }
      }
      throw new Error(`Unexpected RPC: ${name}`)
    },
  }
  const parser = loadCommonJs(
    new URL('../../../../lib/order/registered-customer-analysis-results.ts', import.meta.url),
  )
  const action = loadCommonJs(
    new URL('./analysis-actions.ts', import.meta.url),
    (specifier) => {
      if (specifier.endsWith('/lib/auth/registered-customer')) {
        return { requireRegisteredCustomer: async () => ({ supabase }) }
      }
      if (specifier.endsWith('/lib/order/registered-customer-analyzer-client')) {
        return {
          analyzeRegisteredCustomerFile: async () => { analyzerCalls += 1 },
          checkRegisteredCustomerAnalyzerReadiness: async () => 'ready',
        }
      }
      if (specifier.endsWith('/lib/order/registered-customer-analysis-results')) {
        return parser
      }
      if (specifier.endsWith('/lib/order/registered-customer-submission')) {
        return { normalizeRegisteredCustomerSubmissionId: (value) => value === submissionId ? value : null }
      }
      if (specifier.endsWith('/lib/order/registered-customer-upload-context')) {
        return { parseRegisteredCustomerUploadContext: (value) => value }
      }
      throw new Error(`Unexpected dependency: ${specifier}`)
    },
  )

  const result = await action.proceedToRegisteredCustomerAnalysis(submissionId)

  assert.deepEqual(result, { status: 'ready' })
  assert.equal(analyzerCalls, 0)
  assert.equal(
    rpcCalls.filter(({ name }) => name === 'requeue_registered_customer_stale_colored_analyses').length,
    1,
  )
  assert.equal(
    rpcCalls.filter(({ name }) => name === 'get_registered_customer_file_analysis_results').length,
    2,
  )
})

test('Proceed preserves a completed file while admitting only a newly added valid file', async () => {
  const secondFileId = '00000000-0000-0000-0000-000000000003'
  const payload = {
    submission_id: submissionId,
    service_code: 'colored_print',
    files: [
      {
        file_id: fileId,
        file_sequence: 1,
        original_file_name: 'completed.pdf',
        validation_status: 'valid',
        analysis: {
          status: 'completed',
          total_pages: 1,
          pages: [],
        },
      },
      {
        file_id: secondFileId,
        file_sequence: 2,
        original_file_name: 'new.pdf',
        validation_status: 'valid',
        analysis: null,
      },
    ],
  }
  const analyzerFileIds = []
  const rpcCalls = []
  const supabase = {
    rpc: async (name, args) => {
      rpcCalls.push({ name, args })
      if (name === 'get_registered_customer_upload_context') {
        return { data: { pending_removals: [] }, error: null }
      }
      if (name === 'get_registered_customer_file_analysis_results') {
        return { data: payload, error: null }
      }
      if (name === 'requeue_registered_customer_stale_colored_analyses') {
        return { data: 0, error: null }
      }
      throw new Error(`Unexpected RPC: ${name}`)
    },
  }
  const parser = loadCommonJs(
    new URL('../../../../lib/order/registered-customer-analysis-results.ts', import.meta.url),
  )
  const action = loadCommonJs(
    new URL('./analysis-actions.ts', import.meta.url),
    (specifier) => {
      if (specifier.endsWith('/lib/auth/registered-customer')) {
        return { requireRegisteredCustomer: async () => ({ supabase }) }
      }
      if (specifier.endsWith('/lib/order/registered-customer-analyzer-client')) {
        return {
          analyzeRegisteredCustomerFile: async (analyzerFileId) => {
            analyzerFileIds.push(analyzerFileId)
            const file = payload.files.find(({ file_id }) => file_id === analyzerFileId)
            file.analysis = {
              status: 'queued',
              total_pages: null,
              pages: [],
            }
            return { available: true }
          },
          checkRegisteredCustomerAnalyzerReadiness: async () => 'ready',
        }
      }
      if (specifier.endsWith('/lib/order/registered-customer-analysis-results')) {
        return parser
      }
      if (specifier.endsWith('/lib/order/registered-customer-submission')) {
        return { normalizeRegisteredCustomerSubmissionId: (value) => value === submissionId ? value : null }
      }
      if (specifier.endsWith('/lib/order/registered-customer-upload-context')) {
        return { parseRegisteredCustomerUploadContext: (value) => value }
      }
      throw new Error(`Unexpected dependency: ${specifier}`)
    },
  )

  const result = await action.proceedToRegisteredCustomerAnalysis(submissionId)

  assert.deepEqual(result, { status: 'ready' })
  assert.deepEqual(analyzerFileIds, [secondFileId])
  assert.equal(payload.files[0].analysis.status, 'completed')
  assert.equal(payload.files[1].analysis.status, 'queued')
  assert.equal(
    rpcCalls.filter(({ name }) => name === 'requeue_registered_customer_stale_colored_analyses').length,
    1,
  )
})

for (const status of [null, 'queued', 'processing', 'completed', 'failed']) {
  test(`Registered recovery revalidates missing admission and preserves terminal state: ${status}`, async () => {
    const payload = { submission_id: submissionId, service_code: 'bw_print', files: [{
      file_id: fileId, file_sequence: 1, original_file_name: 'test.pdf', validation_status: 'valid',
      analysis: status === null ? null : { status, total_pages: status === 'completed' ? 1 : null, pages: [] },
    }] }
    const returned = loadActionForPayload(payload)
    await returned.action.recoverRegisteredCustomerAnalysis(submissionId)
    assert.equal(returned.getAnalyzerCalls(), status === null || status === 'queued' || status === 'processing' ? 1 : 0)
    const retry = loadActionForPayload(payload)
    await retry.action.recoverRegisteredCustomerAnalysis(submissionId, true)
    assert.equal(retry.getAnalyzerCalls(), status === 'queued' ? 1 : 0)
  })
}
