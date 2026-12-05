import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const ts = createRequire(import.meta.url)('typescript')
const source = readFileSync(new URL('./registered-draft-participation.tsx', import.meta.url), 'utf8')
const generation = '00000000-0000-4000-8000-000000233999'
let identity = 0
function setup(failJoin = false, trackWrites = false) {
  const calls = [], listeners = new Map()
  let cleanup, interval
  const exports = {}
  const mocks = {
    react: { createContext: () => ({ Provider: 'provider' }), useContext: () => true,
      useEffect: (callback) => { cleanup = callback() } },
    'react/jsx-runtime': { jsx: (type, props) => ({ type, props }) },
  }
  vm.runInNewContext(ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  }).outputText, {
    exports, require: (name) => mocks[name], AbortSignal, AbortController,
    crypto: { randomUUID: () => `00000000-0000-4000-8000-${String(++identity).padStart(12, '0')}` },
    window: { setInterval: (fn, ms) => { interval = { fn, ms }; return 1 }, clearInterval: () => {},
      addEventListener: (name, fn) => listeners.set(name, fn), removeEventListener: (name) => listeners.delete(name) },
    fetch: async (url, options) => {
      calls.push({ url, ...options, body: JSON.parse(options.body) })
      if (failJoin) throw new Error('network unavailable')
      return { ok: true, json: async () => ({ protocol: 1, generation }) }
    },
  })
  const tree = exports.RegisteredDraftParticipation({ submissionId: '00000000-0000-4000-8000-000000233101', children: 'draft', trackWrites })
  return { calls, listeners, tree, cleanup: () => cleanup(), interval: () => interval }
}
const settle = async () => { await new Promise(setImmediate) }

test('join obtains a server generation; renewal never invents one', async () => {
  const state = setup(); await settle()
  assert.equal(state.calls[0].body.action, 'join')
  assert.equal(state.calls[0].body.generation, null)
  state.interval().fn(); await settle()
  assert.equal(state.calls[1].body.action, 'renew')
  assert.equal(state.calls[1].body.generation, generation)
  assert.equal(state.interval().ms, 240_000)
})
test('BFCache departure does not report closure', async () => {
  const state = setup(); await settle()
  state.listeners.get('pagehide')({ persisted: true }); await settle()
  assert.equal(state.calls.length, 1)
})
test('document departure sends an authenticated best-effort close hint', async () => {
  const state = setup(); await settle()
  state.listeners.get('pagehide')({ persisted: false }); await settle()
  assert.equal(state.calls[1].body.action, 'close')
  assert.equal(state.calls[1].keepalive, true)
  assert.equal(state.calls[1].credentials, 'same-origin')
})
test('hidden tabs and React navigation cleanup do not cancel', async () => {
  const state = setup(); await settle()
  assert.equal(state.listeners.has('visibilitychange'), false)
  assert.equal(state.listeners.has('beforeunload'), false)
  state.cleanup(); await settle()
  assert.equal(state.calls.length, 1)
  assert.equal(state.listeners.size, 0)
})
test('lost join retries the same participant without manufacturing server success', async () => {
  const state = setup(true); await settle()
  state.interval().fn(); await settle()
  assert.equal(state.calls[1].body.action, 'join')
  assert.equal(state.calls[1].body.generation, null)
  assert.equal(state.calls[1].body.participantId, state.calls[0].body.participantId)
})
test('separate tabs and reloads receive independent participant identities', async () => {
  const first = setup(), second = setup(); await settle()
  assert.notEqual(first.calls[0].body.participantId, second.calls[0].body.participantId)
})
test('lifecycle participation does not automatically enable incomplete write admission', async () => {
  const state = setup(); await settle()
  assert.equal(state.tree.props.value, true)
  assert.equal(state.tree.props.children.props.value, false)
})
test('write tracking requires its own explicit flag', async () => {
  const state = setup(false, true); await settle()
  assert.equal(state.tree.props.children.props.value, true)
})
