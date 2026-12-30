import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const submissionId = '00000000-0000-0000-0000-000000000001'
const diagnosticEvent = 'swiftpress_registered_order_rpc_diagnostic_v1'
const genericProceedError = {
  status: 'error',
  message: 'Your order could not be locked. Refresh the cost breakdown and try again.',
}
const genericPaymentError = {
  status: 'error',
  message: 'Payment could not be prepared. Please try again.',
}

function loadCommonJs(file, requireModule = () => {
  throw new Error('Unexpected dependency')
}) {
  const source = readFileSync(file, 'utf8')
  const transpiled = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText
  const cjsModule = { exports: {} }
  new Function('exports', 'require', 'module', transpiled)(cjsModule.exports, requireModule, cjsModule)
  return cjsModule.exports
}

function loadDiagnostic() {
  return loadCommonJs(
    new URL('../../../../lib/order/registered-order-rpc-diagnostic.ts', import.meta.url),
    (specifier) => {
      if (specifier === 'server-only') return {}
      throw new Error(`Unexpected diagnostic dependency: ${specifier}`)
    },
  )
}

function loadReviewAction(rpcResult, parseResult) {
  const supabase = { rpc: async () => rpcResult }
  return loadCommonJs(new URL('./review/actions.ts', import.meta.url), (specifier) => {
    if (specifier.endsWith('/lib/auth/registered-customer')) {
      return { requireRegisteredCustomer: async () => ({ supabase }) }
    }
    if (specifier.endsWith('/lib/order/registered-customer-book-binding-cost')) {
      return { parseBookBindingCostPreview: () => parseResult }
    }
    if (specifier.endsWith('/lib/order/registered-customer-bw-print')) {
      return { parseBwCostPreview: () => parseResult }
    }
    if (specifier.endsWith('/lib/order/registered-customer-colored-print')) {
      return { parseColoredCostPreview: () => parseResult }
    }
    if (specifier.endsWith('/lib/order/registered-customer-tarpaulin')) return {parseTarpaulinCost:()=>parseResult}
    if (specifier.endsWith('/lib/order/registered-customer-photo-print')) return {parsePhotoCostPreview:()=>parseResult}
    if (specifier.endsWith('/lib/order/registered-customer-submission')) {
      return {
        normalizeRegisteredCustomerSubmissionId: (value) => value === submissionId ? value : null,
        registeredCustomerPaymentPath: (value) => `/order/draft/${value}/payment`,
      }
    }
    if (specifier.endsWith('/lib/order/registered-order-rpc-diagnostic')) return loadDiagnostic()
    throw new Error(`Unexpected review dependency: ${specifier}`)
  })
}

function loadPaymentAction(rpcResult) {
  const supabase = { rpc: async name => name==='gcash_simulation_mode' ? {data:false,error:null} : rpcResult }
  return loadCommonJs(new URL('./payment/actions.ts', import.meta.url), (specifier) => {
    if (specifier.endsWith('/lib/auth/registered-customer')) {
      return { requireRegisteredCustomer: async () => ({ supabase }) }
    }
    if (specifier.endsWith('/lib/supabase/admin')) return {createAdminClient:()=>{throw Error('Simulation must not be reached')}}
    if (specifier.endsWith('/lib/payments/paymongo')) {
      return { createPayMongoCheckout: async () => { throw new Error('PayMongo must not be reached') } }
    }
    if (specifier.endsWith('/lib/supabase/config')) return { getSiteUrl: () => 'https://example.test' }
    if (specifier.endsWith('/lib/payments/customer-checkout')) return {customerCheckoutOpen:async()=>true,createCustomerCheckout:async()=>{throw new Error('Checkout must not be reached')}}
    if (specifier.endsWith('/lib/payments/mr08-financial-reader')) return {readFinancialState:async()=>null}
    if (specifier.endsWith('/lib/payments/mr08-financial-state')) return {parseFinancialState:()=>null}
    if (specifier.endsWith('/lib/order/registered-customer-submission')) {
      return {
        normalizeRegisteredCustomerSubmissionId: (value) => value === submissionId ? value : null,
        registeredCustomerPaymentPath: (value) => `/order/draft/${value}/payment`,
        registeredCustomerReviewPath: (value) => `/order/draft/${value}/review`,
      }
    }
    if (specifier.endsWith('/lib/order/registered-order-rpc-diagnostic')) return loadDiagnostic()
    throw new Error(`Unexpected payment dependency: ${specifier}`)
  })
}

function loadWebhookRoute(rpcResult) {
  const admin = { rpc: async () => rpcResult }
  return loadCommonJs(new URL('../../../api/paymongo/webhook/route.ts', import.meta.url), (specifier) => {
    if (specifier.endsWith('/lib/payments/paymongo')) {
      return {
        verifyPayMongoWebhookSignature: () => true,
        isPayMongoPaidNotification:()=>true,
        parsePayMongoPaidEvents: () => [{
          paymentId: submissionId,
          checkoutSessionId: 'cs_test',
          providerPaymentId: 'pay_test',
          amountCentavos: 100,
          paidAt: '2026-09-03T00:00:00.000Z',
          eventId: 'evt_test',
          livemode: false,
        }],
      }
    }
    if (specifier.endsWith('/lib/supabase/admin')) return { createAdminClient: () => admin }
    if (specifier.endsWith('/lib/order/registered-order-rpc-diagnostic')) return loadDiagnostic()
    throw new Error(`Unexpected webhook dependency: ${specifier}`)
  })
}

async function captureDiagnostic(operation) {
  const calls = []
  const original = console.error
  console.error = (...args) => calls.push(args)
  try {
    const result = await operation()
    assert.equal(calls.length, 1)
    assert.equal(calls[0][0], diagnosticEvent)
    return { result, diagnostic: calls[0][1] }
  } finally {
    console.error = original
  }
}

function assertOnlyApprovedKeys(diagnostic, includesServiceCode) {
  const keys = [
    'code', 'data_is_null', 'data_type', 'details', 'event', 'hint', 'message', 'rpc', 'stage',
    ...(includesServiceCode ? ['service_code'] : []),
  ]
  assert.deepEqual(Object.keys(diagnostic).sort(), keys.sort())
}

test('diagnostic error metadata redacts every approved sensitive-value class before truncation', async () => {
  const { logRegisteredOrderRpcDiagnostic } = loadDiagnostic()
  const sensitiveCases = [
    ['UUID', '11111111-1111-1111-1111-111111111111', '[redacted-uuid]'],
    ['email', 'person@example.test', '[redacted-email]'],
    ['URL', 'https://private.example.test/customer/path', '[redacted-url]'],
    ['JWT-like token', `${'a'.repeat(16)}.${'b'.repeat(16)}.${'c'.repeat(16)}`, '[redacted-token]'],
    ['Bearer authorization', 'Bearer highly-sensitive-credential', '[redacted-authorization]'],
    ['Basic authorization', 'Basic highly-sensitive-credential', '[redacted-authorization]'],
    ['sb_secret key', 'sb_secret_highlysensitive', '[redacted-key]'],
    ['sb_publishable key', 'sb_publishable_highlysensitive', '[redacted-key]'],
    ['sk_test key', 'sk_test_highlysensitive', '[redacted-key]'],
    ['sk_live key', 'sk_live_highlysensitive', '[redacted-key]'],
    ['pay provider reference', 'pay_HighlySensitive123', '[redacted-provider-reference]'],
    ['cs provider reference', 'cs_HighlySensitive123', '[redacted-provider-reference]'],
    ['Windows path', 'C:\\private\\customer\\artifact.txt', '[redacted-path]'],
    ['PDF filename', 'private-customer-file.pdf', '[redacted-filename]'],
    ['DOCX filename', 'private-customer-file.docx', '[redacted-filename]'],
  ]

  for (const [name, sensitiveValue, expectedRedaction] of sensitiveCases) {
    const { diagnostic } = await captureDiagnostic(() =>
      logRegisteredOrderRpcDiagnostic({
        rpc: 'proceed_registered_customer_bw_print_submission',
        stage: 'rpc_error',
        error: { message: sensitiveValue },
        data: null,
      }))

    assert.equal(diagnostic.message, expectedRedaction, `${name} must be redacted`)
    assert.equal(diagnostic.message.includes(sensitiveValue), false, `${name} must not leak`)
  }

  const boundaryPrefix = `${'x'.repeat(989)} `
  const boundarySecret = 'sb_secret_boundaryvaluecontinuespastthelimit'
  const { diagnostic } = await captureDiagnostic(() =>
    logRegisteredOrderRpcDiagnostic({
      rpc: 'proceed_registered_customer_bw_print_submission',
      stage: 'rpc_error',
      error: { message: `${boundaryPrefix}${boundarySecret}` },
      data: null,
    }))

  assert.equal(diagnostic.message.length, 1000)
  assert.equal(diagnostic.message.includes('sb_secret_'), false)
  assert.equal(diagnostic.message.includes(boundarySecret.slice(0, 10)), false)
})

test('Proceed RPC error logs sanitized metadata and preserves the generic customer result', async () => {
  const sensitiveUuid = '11111111-1111-1111-1111-111111111111'
  const action = loadReviewAction({
    data: null,
    error: {
      code: '42501',
      message: `Denied for ${sensitiveUuid} and person@example.test`,
      details: 'See https://private.example.test/path',
      hint: 'Retry safely',
    },
  }, null)

  const { result, diagnostic } = await captureDiagnostic(() =>
    action.proceedBookBindingSubmission(submissionId, 'bw_print'))

  assert.deepEqual(result, genericProceedError)
  assertOnlyApprovedKeys(diagnostic, true)
  assert.equal(diagnostic.stage, 'rpc_error')
  assert.equal(diagnostic.rpc, 'proceed_registered_customer_bw_print_submission')
  assert.equal(diagnostic.service_code, 'bw_print')
  assert.equal(diagnostic.data_is_null, true)
  assert.equal(diagnostic.data_type, 'null')
  assert.equal(JSON.stringify(diagnostic).includes(sensitiveUuid), false)
  assert.equal(JSON.stringify(diagnostic).includes('person@example.test'), false)
  assert.equal(JSON.stringify(diagnostic).includes('private.example.test'), false)
})

test('Proceed parser rejection logs only runtime shape and preserves the generic customer result', async () => {
  const rawData = { secret_marker: 'must-not-be-logged', payment_id: submissionId }
  const action = loadReviewAction({ data: rawData, error: null }, null)

  const { result, diagnostic } = await captureDiagnostic(() =>
    action.proceedBookBindingSubmission(submissionId, 'colored_print'))

  assert.deepEqual(result, genericProceedError)
  assertOnlyApprovedKeys(diagnostic, true)
  assert.equal(diagnostic.stage, 'parser_rejection')
  assert.equal(diagnostic.rpc, 'proceed_registered_customer_colored_print_submission')
  assert.equal(diagnostic.data_is_null, false)
  assert.equal(diagnostic.data_type, 'object')
  assert.equal(JSON.stringify(diagnostic).includes('must-not-be-logged'), false)
  assert.equal(JSON.stringify(diagnostic).includes(submissionId), false)
})

test('payment RPC error logs sanitized metadata and preserves the generic customer result', async () => {
  const action = loadPaymentAction({
    data: undefined,
    error: { code: 'PGRST202', message: 'Function unavailable', details: null, hint: null },
  })

  const { result, diagnostic } = await captureDiagnostic(() =>
    action.startPayMongoCheckout(submissionId))

  assert.deepEqual(result, genericPaymentError)
  assertOnlyApprovedKeys(diagnostic, false)
  assert.equal(diagnostic.stage, 'rpc_error')
  assert.equal(diagnostic.rpc, 'get_or_create_registered_customer_paymongo_payment')
  assert.equal(diagnostic.data_is_null, false)
  assert.equal(diagnostic.data_type, 'undefined')
})

test('payment response-shape rejection logs no raw result and preserves the generic customer result', async () => {
  const rawData = [{ secret_marker: 'must-not-be-logged', payment_id: submissionId }]
  const action = loadPaymentAction({ data: rawData, error: null })

  const { result, diagnostic } = await captureDiagnostic(() =>
    action.startPayMongoCheckout(submissionId))

  assert.deepEqual(result, genericPaymentError)
  assertOnlyApprovedKeys(diagnostic, false)
  assert.equal(diagnostic.stage, 'parser_rejection')
  assert.equal(diagnostic.data_is_null, false)
  assert.equal(diagnostic.data_type, 'array')
  assert.equal(JSON.stringify(diagnostic).includes('must-not-be-logged'), false)
  assert.equal(JSON.stringify(diagnostic).includes(submissionId), false)
})

test('webhook finalizer RPC error is sanitized and retains the HTTP 500 contract', async () => {
  const sensitiveUuid = '11111111-1111-1111-1111-111111111111'
  const route = loadWebhookRoute({
    data: null,
    error: {
      code: '57014',
      message: `Timed out for ${sensitiveUuid} and cs_PrivateReference123`,
      details: 'private-customer-file.pdf',
      hint: null,
    },
  })
  const request = {
    text: async () => '{}',
    headers: { get: () => 'trusted-test-signature' },
  }

  const { result: response, diagnostic } = await captureDiagnostic(() => route.POST(request))

  assert.equal(response.status, 500)
  assert.deepEqual(await response.json(), { received: false })
  assertOnlyApprovedKeys(diagnostic, false)
  assert.equal(diagnostic.rpc, 'confirm_paymongo_payment')
  assert.equal(diagnostic.stage, 'rpc_error')
  assert.equal(diagnostic.code, '57014')
  assert.equal(JSON.stringify(diagnostic).includes(sensitiveUuid), false)
  assert.equal(JSON.stringify(diagnostic).includes('cs_PrivateReference123'), false)
  assert.equal(JSON.stringify(diagnostic).includes('private-customer-file.pdf'), false)
})
