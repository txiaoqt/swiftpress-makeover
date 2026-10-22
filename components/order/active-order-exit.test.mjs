import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
const source = readFileSync(new URL('./active-order-exit.tsx', import.meta.url), 'utf8')
const submissionId = '00000000-0000-4000-8000-000000000301'

function setup({ status = 'accepted', throws = false, kind = 'main', response } = {}) {
  const calls = { cancellations: [], consumed: [], navigation: [], messages: [], closed: 0, opened: 0 }
  const pending = []
  let refIndex = 0
  const exports = {}
  const element = (type, props) => ({ type, props })
  const mocks = {
    react: {
      useId: () => 'dialog-label',
      useRef: (initial) => ({ current: refIndex++ === 0
        ? { close: () => calls.closed++, showModal: () => calls.opened++ } : initial }),
      useState: (initial) => [initial, (value) => calls.messages.push(value)],
      useTransition: () => [false, (callback) => pending.push(callback())],
    },
    'react/jsx-runtime': { jsx: element, jsxs: element, Fragment: 'fragment' },
    'next/navigation': { useRouter: () => ({ push: (path) => calls.navigation.push(path) }) },
    '../../app/order/draft/[submissionId]/cancel-actions': {
      cancelRegisteredCustomerActiveOrderAction: async (id) => {
        calls.cancellations.push(id)
        if (throws) throw new Error('private transport failure')
        return response ?? { status }
      },
    },
    '../../lib/order/registered-customer-analysis-cycle': {
      consumeRegisteredCustomerAnalysisCycle: (id) => calls.consumed.push(id),
    },
  }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: {
    module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX,
  } }).outputText, { exports, require: (name) => {
    assert.ok(Object.hasOwn(mocks, name), `Unexpected dependency: ${name}`)
    return mocks[name]
  } })
  const tree = exports.ActiveOrderExit({ submissionId, kind, className: '' })
  function button(label, node = tree) {
    if (!node || typeof node !== 'object') return null
    if (node.type === 'button' && node.props.children === label) return node.props.onClick
    const children = node.props?.children
    for (const child of Array.isArray(children) ? children : [children]) {
      const found = button(label, child)
      if (found) return found
    }
    return null
  }
  return { calls, click: async (label) => {
    const handler = button(label)
    assert.equal(typeof handler, 'function')
    handler()
    await Promise.all(pending)
  } }
}

test('STAY closes the confirmation without cancellation or navigation', async () => {
  const flow = setup()
  await flow.click('STAY')
  assert.equal(flow.calls.closed, 1)
  assert.deepEqual(flow.calls.cancellations, [])
  assert.deepEqual(flow.calls.navigation, [])
  assert.deepEqual(flow.calls.consumed, [])
})

for (const status of ['accepted', 'already_canceled']) {
  for (const [kind, path] of [['main', '/dashboard'], ['cancel', '/dashboard'], ['choose-service', '/order/new']]) {
    test(`${status} permits only the expected ${kind} exit`, async () => {
      const flow = setup({ status, kind })
      await flow.click('LEAVE')
      assert.deepEqual(flow.calls.cancellations, [submissionId])
      assert.deepEqual(flow.calls.consumed, [submissionId])
      assert.deepEqual(flow.calls.navigation, [path])
      assert.equal(flow.calls.closed, 1)
    })
  }
}

for (const options of [{ status: 'protected' }, { status: 'unavailable' },
  { status: 'unexpected' }, { response: {} }, { throws: true }]) {
  test(`unsafe cancellation result ${JSON.stringify(options)} retains the current order`, async () => {
    const flow = setup(options)
    await flow.click('LEAVE')
    assert.deepEqual(flow.calls.cancellations, [submissionId])
    assert.deepEqual(flow.calls.navigation, [])
    assert.deepEqual(flow.calls.consumed, [])
    assert.equal(flow.calls.closed, 0)
    const message = flow.calls.messages.at(-1)
    assert.match(message, options.status === 'protected' ? /can no longer be canceled here/ : /could not safely cancel/)
    assert.doesNotMatch(message, /private transport/)
  })
}

test('a protected result releases the local submission lock for a later retry', async () => {
  const flow = setup({ status: 'protected' })
  await flow.click('LEAVE')
  await flow.click('LEAVE')
  assert.equal(flow.calls.cancellations.length, 2)
  assert.deepEqual(flow.calls.navigation, [])
})

test('concurrent LEAVE clicks submit one cancellation and one navigation', async () => {
  const flow = setup()
  await Promise.all([flow.click('LEAVE'), flow.click('LEAVE')])
  assert.deepEqual(flow.calls.cancellations, [submissionId])
  assert.deepEqual(flow.calls.navigation, ['/dashboard'])
  assert.equal(flow.calls.closed, 1)
})
