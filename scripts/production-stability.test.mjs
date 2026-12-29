import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { createHash } from 'node:crypto'
import test from 'node:test'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const read = path => readFileSync(path, 'utf8')
function load(path, dependencies) {
  const loaded = { exports: {} }
  const output = ts.transpileModule(read(path), { compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX,
  } }).outputText
  new Function('exports', 'module', 'require', output)(loaded.exports, loaded, name => {
    if (name in dependencies) return dependencies[name]
    if (name === 'react/jsx-runtime') return require(name)
    throw new Error(`Unexpected dependency: ${name}`)
  })
  return loaded.exports
}
const sid = '00000000-0000-4000-8000-000000267101'
const parser = load('lib/order/registered-customer-analysis-results.ts', {})
const ok = data => ({ data, error: null })
const failed = code => ({ data: null, error: { code, message: 'private document.pdf /storage/private', details: 'private SQL parameter' } })

test('migration predecessor fingerprint matches the exact committed definition plus installed retention injection', () => {
  const historical = read('supabase/migrations/20261130060000_prepare_exact_orphan_attempt_cleanup.sql').replace(/\r\n/g, '\n')
  const body = historical.split('CREATE FUNCTION swiftpress_abandoned_drafts.orphan_due')[1].split('AS $f$')[1].split('$f$;')[0]
  const retention = read('supabase/migrations/20261201160000_trusted_file_retention.sql')
  const predicate = retention.match(/\('swiftpress_abandoned_drafts\.orphan_due\(uuid\)','(.*?)'\),/)[1].replace(/''/g, "'")
  // Reproduce PostgreSQL's 1-based overlay at pos+5, immediately after BEGIN.
  const at = body.indexOf('BEGIN\n') + 5
  const installed = body.slice(0, at) + '\n IF EXISTS(' + predicate + ') THEN RETURN NULL; END IF;\n' + body.slice(at)
  const fingerprint = createHash('md5').update(installed).digest('hex')
  const migration = read('supabase/migrations/20261201165300_correct_orphan_due_record_alias.sql')
  assert.equal(migration.match(/md5\(replace\(prosrc,.*?\)\)='([a-f0-9]+)'/)[1], fingerprint)
  assert.equal(migration.match(/\$old\$(.*?)\$old\$/s)[1], predicate)
  const corrected = migration.match(/\$new\$(.*?)\$new\$/s)[1]
  assert.equal(corrected.replace(/guard_write/g, 'w').replace(/guard_submission/g, 's'), predicate)
})
function analysisPage(responses, logs = []) {
  const dependencies = {
    '@/web/link': {},
    '@/web/nav': {
      notFound() { throw new Error('TEST_404') },
      redirect(path) { throw new Error(`TEST_REDIRECT:${path}`) },
    },
  }
  const path = 'app/order/draft/[submissionId]/analysis/page.tsx'
  // Explicitly stub UI imports; the real result parser still validates responses.
  const source = read(path)
  for (const match of source.matchAll(/from '([^']+)'/g)) {
    if (!(match[1] in dependencies)) dependencies[match[1]] = {}
  }
  Object.assign(dependencies, {
    '../../../../../lib/auth/registered-customer': { requireRegisteredCustomer: async () => ({
      supabase: { rpc: async rpc => { assert.ok(rpc in responses, rpc); return responses[rpc] } },
    }) },
    '../../../../../lib/order/registered-customer-analysis-results': parser,
    '../../../../../lib/order/registered-customer-submission': {
      normalizeRegisteredCustomerSubmissionId: value => value === sid ? value : null,
      registeredCustomerDraftPath: value => `/order/draft/${value}`,
      registeredCustomerConfigurationPath: value => `/order/draft/${value}/configuration`,
    },
    '../../../../../lib/order/registered-customer-analysis-observation': { registeredCustomerAnalysisObservationState: () => 'processing' },
    '../../../../../lib/order/registered-order-rpc-diagnostic': { logRegisteredOrderRpcDiagnostic: value => logs.push(value) },
  })
  return load(path, dependencies).default
}

test('analysis read failures distinguish confidential absence from dependency failure', async t => {
  for (const code of ['P0002', '42501', '57014', 'PGRST000', 'PGRST002', 'PGRST202', '42883', '55000', 'XX000', '']) {
    await t.test(code || 'network/no code', async () => {
      const logs = []
      const page = analysisPage({
        get_registered_customer_review_service: ok('book_binding'),
        get_registered_customer_file_analysis_results: failed(code),
      }, logs)
      await assert.rejects(page({ params: Promise.resolve({ submissionId: sid }) }), error => {
        assert.equal(error.message === 'TEST_404', ['P0002', '42501'].includes(code))
        assert.doesNotMatch(error.message, /private|SQL|storage/)
        return true
      })
      assert.deepEqual(logs[0].error, { code })
      assert.equal(logs[0].data, null)
    })
  }
})

test('invalid identifier, malformed present result, service failure and in-progress navigation', async () => {
  await assert.rejects(analysisPage({})({ params: Promise.resolve({ submissionId: 'invalid' }) }), /TEST_404/)
  for (const data of [null, {}, { submission_id: sid, files: [] }]) {
    const logs = []
    await assert.rejects(analysisPage({
      get_registered_customer_review_service: ok('book_binding'),
      get_registered_customer_file_analysis_results: ok(data),
    }, logs)({ params: Promise.resolve({ submissionId: sid }) }), /invalid analysis response/)
    assert.equal(logs[0].stage, 'parser_rejection')
  }
  await assert.rejects(analysisPage({ get_registered_customer_review_service: failed('57014') })({ params: Promise.resolve({ submissionId: sid }) }), /could not load the order service/)
  await assert.rejects(analysisPage({
    get_registered_customer_review_service: ok('book_binding'),
    get_registered_customer_file_analysis_results: ok({ submission_id: sid, service_code: 'book_binding', files: [] }),
  })({ params: Promise.resolve({ submissionId: sid }) }), new RegExp(`TEST_REDIRECT:/order/draft/${sid}$`))
  await assert.rejects(analysisPage({ get_registered_customer_review_service: ok('tarpaulin_printing') })({ params: Promise.resolve({ submissionId: sid }) }), /TEST_REDIRECT:.*\/configuration/)
})

test('participation route only classifies established lifecycle conflicts as 409', async () => {
  const previous = process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED
  process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED = 'true'
  try {
    for (const [code, expected] of [['55000', 409], ['PT409', 409], ['42501', 403], ['57014', 503], ['PGRST202', 503], ['42883', 503], ['XX000', 503]]) {
      const logs = []
      const { POST } = load('app/api/order/draft-participation/route.ts', {
        '@/web/edge/runtime.mjs': { PortalResponse: { json: (body, options) => Response.json(body, options) } },
        '../../../../lib/supabase/server': { createClient: async () => ({
          auth: { getClaims: async () => ok({ claims: { sub: sid } }) },
          rpc: () => ({ abortSignal: async () => failed(code) }),
        }) },
        '../../../../lib/order/registered-order-rpc-diagnostic': { logRegisteredOrderRpcDiagnostic: value => logs.push(value) },
      })
      const response = await POST(new Request('https://local.invalid/api/order/draft-participation', {
        method: 'POST', headers: { Origin: 'https://local.invalid', 'Content-Type': 'application/json' },
        body: JSON.stringify({ submissionId: sid, participantId: sid, generation: null, action: 'join' }),
      }))
      assert.equal(response.status, expected, code)
      assert.deepEqual(await response.json(), {})
      assert.deepEqual(logs[0].error, { code })
    }
  } finally {
    if (previous === undefined) delete process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED
    else process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED = previous
  }
})

test('configuration mutation failure and post-save preview failure remain distinct, without mutation retries', async () => {
  for (const service of ['bw_print', 'colored_print']) {
    for (const legacy of [false, true]) for (const mutationFails of [true, false]) {
      const calls = [], logs = []
      const path = 'app/order/draft/[submissionId]/configuration/actions.ts'
      const dependencies = {}
      for (const match of read(path).matchAll(/from '([^']+)'/g)) dependencies[match[1]] = {}
      Object.assign(dependencies, {
        '@/lib/order/finishing-semantics': { isPhysicalFinishing: () => false, finishingSaveError: () => null },
        '../../../../../lib/auth/registered-customer': { requireRegisteredCustomer: async () => ({ supabase: {
          rpc: async name => {
            calls.push(name)
            if (name === 'save_and_quote_customer_document') {
              if (legacy) return failed('PGRST202')
              return mutationFails ? failed('57014') : ok({ configuration: { valid: true }, pending: false, quote: null, pricing_error: '55000' })
            }
            return name.startsWith('set_') && !mutationFails ? ok({ valid: true }) : failed('57014')
          },
        } }) },
        '../../../../../lib/order/registered-customer-book-binding-configuration': { postgresIntegerMaximum: 2147483647 },
        '../../../../../lib/order/registered-customer-submission': { normalizeRegisteredCustomerSubmissionId: value => value },
        '../../../../../lib/order/registered-customer-bw-print': {
          isBwPaperSize: value => value === 'a4', parseBwPrintConfiguration: value => value?.valid ? value : null,
        },
        '../../../../../lib/order/registered-customer-colored-print': {
          isColoredPaperSize: value => value === 'a4', isValidColoredStockSize: () => true,
          parseColoredPrintConfiguration: value => value?.valid ? value : null,
        },
        '../../../../../lib/order/registered-order-rpc-diagnostic': { logRegisteredOrderRpcDiagnostic: value => logs.push(value) },
      })
      const actions = load(path, dependencies)
      const action = service === 'bw_print' ? actions.saveRegisteredCustomerBwPrintConfiguration : actions.saveRegisteredCustomerColoredPrintConfiguration
      const result = await action(sid, {
        paper_size: 'a4', paper_stock: null, quantity: '1', finishing_code: 'none', folder_quantity: null, lamination_targets: [],
      })
      assert.equal(result.status, 'error')
      assert.equal(/were saved/.test(result.message), !mutationFails)
      assert.equal(calls[0], 'save_and_quote_customer_document')
      assert.equal(calls.filter(name => name.startsWith('set_')).length, legacy ? 1 : 0)
      assert.equal(calls.length, legacy ? (mutationFails ? 2 : 3) : 1)
      if (mutationFails) {
        assert.equal(logs[0].rpc, `set_registered_customer_${service}_configuration`)
        assert.deepEqual(logs[0].error, { code: '57014' })
        assert.equal(logs[0].data, null)
      }
    }
  }
})

// Exercise the effect with controlled requests and browser events, including
// a pending response after unmount. No real network or wall-clock timers.
function participantHarness(fetchImpl) {
  let cleanup
  const timers = new Map(), events = new Map(), calls = []
  const oldWindow = globalThis.window, oldFetch = globalThis.fetch
  globalThis.window = {
    setInterval(fn) { timers.set(1, fn); return 1 }, clearInterval(id) { timers.delete(id) },
    addEventListener(name, fn) { events.set(name, fn) }, removeEventListener(name) { events.delete(name) },
  }
  globalThis.fetch = async (_url, options) => { calls.push(options); return fetchImpl(options) }
  const { RegisteredDraftParticipation } = load('components/order/registered-draft-participation.tsx', {
    react: { createContext: () => ({ Provider: () => null }), useContext: () => false, useEffect: fn => { cleanup = fn() } },
  })
  RegisteredDraftParticipation({ submissionId: sid, children: null })
  return { timers, events, calls, cleanup: () => cleanup(), restore() {
    cleanup(); globalThis.window = oldWindow; globalThis.fetch = oldFetch
  } }
}
const settle = () => new Promise(resolve => setImmediate(resolve))

test('terminal participation rejection stops renewals and pageshow requests', async () => {
  for (const status of [401, 403, 404, 409]) {
    const harness = participantHarness(async () => ({ status, ok: false }))
    try {
      await settle()
      assert.equal(harness.timers.size, 0)
      harness.events.get('pageshow')()
      await settle()
      assert.equal(harness.calls.length, 1)
    } finally { harness.restore() }
  }
})

test('transient participation failure retains participant and token; BFCache remains supported', async () => {
  let count = 0
  const harness = participantHarness(async () => ++count === 2 ? { status: 503, ok: false } :
    { status: 200, ok: true, json: async () => ({ generation: sid }) })
  try {
    await settle()
    harness.timers.get(1)(); await settle()
    assert.equal(harness.timers.size, 1)
    harness.events.get('pagehide')({ persisted: true }); await settle()
    assert.equal(harness.calls.length, 2)
    harness.events.get('pageshow')(); await settle()
    const bodies = harness.calls.map(call => JSON.parse(call.body))
    assert.deepEqual(bodies.map(body => body.action), ['join', 'renew', 'renew'])
    assert.equal(new Set(bodies.map(body => body.participantId)).size, 1)
    assert.equal(bodies[2].generation, sid)
  } finally { harness.restore() }
})

test('unmount aborts pending participation and removes all callbacks', async () => {
  let finish
  const harness = participantHarness(() => new Promise(resolve => { finish = resolve }))
  try {
    assert.equal(harness.calls[0].signal.aborted, false)
    harness.cleanup()
    assert.equal(harness.calls[0].signal.aborted, true)
    assert.equal(harness.timers.size, 0)
    assert.equal(harness.events.size, 0)
    finish({ status: 200, ok: true, json: async () => ({ generation: sid }) })
    await settle()
    assert.equal(harness.calls.length, 1)
  } finally { harness.restore() }
})


test('one customer RPC saves and quotes each service, including unfinished analysis', async () => {
  const path = 'app/order/draft/[submissionId]/configuration/actions.ts'
  for (const [service, action] of Object.entries({
    bw_print: 'saveRegisteredCustomerBwPrintConfiguration',
    colored_print: 'saveRegisteredCustomerColoredPrintConfiguration',
    book_binding: 'saveRegisteredCustomerBookBindingConfiguration',
  })) for (const pending of [false, true]) {
    const calls = []
    const configuration = { submission_id: sid, quantity: 2 }
    const quote = { total_amount: 354 }
    const mocks = {
      requireRegisteredCustomer: async () => ({ supabase: { rpc: async (name, args) => {
        calls.push([name, args])
        return ok({ configuration, pending, quote: pending ? null : quote })
      } } }),
      normalizeRegisteredCustomerSubmissionId: value => value,
      registeredCustomerReviewPath: () => '/review',
      postgresIntegerMaximum: 2147483647, postgresSmallintMaximum: 32767,
      isColoredPaperSize: () => true, isValidColoredStockSize: () => true,
      finishingSaveError: () => null, isPhysicalFinishing: () => false, isBwPaperSize: () => true, isBookBindingPaperSize: () => true,
      parseRegisteredCustomerBookBindingConfiguration: value => value,
      parseBwPrintConfiguration: value => value, parseColoredPrintConfiguration: value => value,
      parseBookBindingCostPreview: value => value, parseBwCostPreview: value => value,
      parseColoredCostPreview: value => value, documentCostDisplay: (_, value) => value,
    }
    const dependencies = Object.fromEntries([...read(path).matchAll(/from '([^']+)'/g)].map(m => [m[1], mocks]))
    const result = await load(path, dependencies)[action](sid, {
      paper_size: 'short', paper_stock: null, quantity: '2', finishing_code: 'none',
      folder_quantity: null, lamination_targets: [], book_title_line_count: '0', book_name_count: '0',
    })
    assert.equal(result.status, 'success', service)
    assert.equal(result.preview, pending ? undefined : quote)
    assert.equal(calls.length, 1)
    assert.equal(calls[0][0], 'save_and_quote_customer_document')
    assert.equal(calls[0][1].p_service, service)
    assert.equal(calls[0][1].p_quantity, 2)
  }
})
