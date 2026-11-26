// Deterministic request-count comparison, not a hosted latency/load benchmark.
import { execFileSync } from 'node:child_process'
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import ts from 'typescript'

const baseline = '8754d8ab181937ca14539afc7056ea3baabfd421'
const path = 'app/order/draft/[submissionId]/analysis-actions.ts'
const id = '00000000-0000-4000-8000-000000000001'
const ids = ['00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003']
const load = (source, dependencies = {}) => {
  const module = { exports: {} }
  new Function('exports', 'require', 'module', ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText)(module.exports, name => dependencies[name], module)
  return module.exports
}
const parser = load(readFileSync('lib/order/registered-customer-analysis-results.ts', 'utf8'))
const oldSource = execFileSync('git', ['show', `${baseline}:${path}`], { encoding: 'utf8' })
const newSource = readFileSync(path, 'utf8')

async function measure(source, scenario) {
  const files = ids.slice(0, scenario === 'completed' ? 1 : 2).map((file_id, index) => ({
    file_id, file_sequence: index + 1, original_file_name: 'synthetic.pdf', validation_status: 'valid',
    analysis: index === 0 ? { status: 'completed', total_pages: 1, pages: [] } : null,
  }))
  const counts = { claimsChecks: 0, backendRpcCalls: 0, analyzerRequests: 0, resultReads: 0 }
  const client = { rpc: async (name, args) => {
    counts.backendRpcCalls++
    if (name === 'current_user_role') return { data: 'customer', error: null }
    if (name === 'get_registered_customer_upload_context') return { data: { pending_removals: [] }, error: null }
    if (name === 'get_registered_customer_file_analysis_results') {
      counts.resultReads++
      return { data: { submission_id: id, service_code: 'colored_print', files: structuredClone(files) }, error: null }
    }
    if (name === 'requeue_registered_customer_stale_colored_analyses') {
      return { data: 0, error: scenario === 'stale_cancellation' ? { code: '57014' } : null }
    }
    if (name === 'queue_registered_customer_file_analysis') {
      files.find(file => file.file_id === args.p_file_id).analysis ??= { status: 'queued', total_pages: null, pages: [] }
      return { data: ids[0], error: null }
    }
    throw new Error(`Unmeasured RPC: ${name}`)
  } }
  const admission = load(readFileSync('lib/order/analysis-admission.ts', 'utf8'), {
    'server-only': {}, '../supabase/admin': { createAdminClient: () => client },
    '../backend/rpc-failure': { reportRpcFailure() {} },
  })
  const actions = load(source, {
    '../../../../lib/auth/registered-customer': { requireRegisteredCustomer: async () => {
      counts.claimsChecks++
      await client.rpc('current_user_role')
      return { supabase: client }
    } },
    '../../../../lib/order/registered-customer-analyzer-client': { analyzeRegisteredCustomerFile: async fileId => {
      counts.analyzerRequests++
      files.find(file => file.file_id === fileId).analysis ??= { status: 'queued', total_pages: null, pages: [] }
      return { available: true }
    } },
    '../../../../lib/order/registered-customer-analysis-results': parser,
    '../../../../lib/order/registered-customer-submission': { normalizeRegisteredCustomerSubmissionId: value => value === id ? value : null },
    '../../../../lib/order/registered-customer-upload-context': { parseRegisteredCustomerUploadContext: value => value },
    '../../../../lib/order/analysis-admission': admission,
    '../../../../lib/backend/read-recovery': { readWithRecovery: async (_operation, read) => read() },
  })
  const result = await actions.proceedToRegisteredCustomerAnalysis(id)
  return { ...counts, outcome: result.status, persistedStates: files.map(file => file.analysis?.status ?? null) }
}

const results = { baseline, kind: 'deterministic call-count and fault-injection harness; no cloud latency claim', scenarios: {} }
for (const scenario of ['completed', 'new_sibling', 'stale_cancellation']) {
  const before = await measure(oldSource, scenario), after = await measure(newSource, scenario)
  results.scenarios[scenario] = { before, after,
    backendRequestReductionPct: Math.round((1 - after.backendRpcCalls / before.backendRpcCalls) * 1000) / 10 }
}
writeFileSync(resolve('qa-local-evidence/srpc/request-comparison.json'), JSON.stringify(results, null, 2))
console.log(JSON.stringify(results, null, 2))
