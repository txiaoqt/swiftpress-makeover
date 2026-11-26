import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import vm from 'node:vm'

function load(path, dependencies = {}, timers = [], logs = []) {
  const exports = {}
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, require: name => dependencies[name],
    setTimeout: (done, delay) => { timers.push(delay); done() },
    console: { error: (...args) => logs.push(args) }, Math })
  return exports
}
const diagnostic = load('./rpc-failure.ts')

test('failure vocabulary distinguishes transaction aborts, permanent decisions and uncertainty', () => {
  for (const [code, category] of Object.entries({
    '57014': 'statement_timeout', '40001': 'serialization_failure', '40P01': 'deadlock',
    '55P03': 'lock_contention', 'PT409': 'business_state', '42501': 'authorization',
    '28000': 'invalid_session', '22023': 'invalid_input', 'PGRST202': 'missing_contract',
    '08006': 'uncertain_transport', 'PGRST003': 'temporary_unavailability',
  })) assert.equal(diagnostic.classifyRpcFailure({ code, message: 'private' }), category)
  assert.equal(diagnostic.classifyRpcFailure(new TypeError('private')), 'uncertain_transport')
})

for (const code of ['57014', '40001', '40P01', '55P03', 'PGRST003', '08006']) {
  test(`safe read retries ${code} once with bounded jitter and fresh authoritative output`, async () => {
    const delays = [], logs = []
    const api = load('./read-recovery.ts', { './rpc-failure': load('./rpc-failure.ts', {}, [], logs) }, delays)
    let calls = 0
    const final = { data: { current: true }, error: null }
    const result = await api.readWithRecovery('get_manual_service_configuration', async () =>
      ++calls === 1 ? { data: null, error: { code, message: 'customer secret' } } : final)
    assert.equal(result, final)
    assert.equal(calls, 2)
    assert.equal(delays.length, 1)
    assert.ok(delays[0] >= 100 && delays[0] <= 250)
    assert.ok(!JSON.stringify(logs).includes('customer secret'))
  })
}

test('persistent transient reads stop at two attempts; transport throws remain bounded', async () => {
  const api = load('./read-recovery.ts', { './rpc-failure': diagnostic })
  let calls = 0
  const response = { data: null, error: { code: '57014' } }
  assert.equal(await api.readWithRecovery('get_manual_service_configuration', async () => { calls++; return response }), response)
  assert.equal(calls, 2)
  calls = 0
  await assert.rejects(api.readWithRecovery('get_manual_service_configuration', async () => {
    calls++; throw new TypeError('network')
  }), /network/)
  assert.equal(calls, 2)
})

test('permanent errors and malformed successful responses are never retried or replaced', async () => {
  const api = load('./read-recovery.ts', { './rpc-failure': diagnostic })
  for (const error of [null, { code: '42501' }, { code: '28000' }, { code: 'PT409' },
    { code: 'PGRST202' }, { code: '42883' }, { code: '22023' }, { code: 'XX000' }]) {
    let calls = 0
    const response = { data: { malformed: true }, error }
    assert.equal(await api.readWithRecovery('get_manual_service_configuration', async () => { calls++; return response }), response)
    assert.equal(calls, 1)
  }
})
