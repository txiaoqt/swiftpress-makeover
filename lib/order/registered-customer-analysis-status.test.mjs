import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import ts from 'typescript'
function load(name) {
  const module = { exports: {} }
  const code = ts.transpileModule(readFileSync(new URL(name, import.meta.url), 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
  new Function('module', 'exports', code)(module, module.exports)
  return module.exports
}
const { observeRegisteredCustomerAnalysis, parseRegisteredCustomerAnalysisStatus } = load('./registered-customer-analysis-status.ts')
const { registeredCustomerAnalysisObservationState } = load('./registered-customer-analysis-observation.ts')
const id = '00000000-0000-0000-0000-000000700101'
const status = state => ({ submission_id: id, files: [{ file_id: '00000000-0000-0000-0000-000000700201', analysis: { status: state } }] })
const flush = () => new Promise(resolve => setImmediate(resolve))
function harness(read, now = () => 0) {
  const timers = new Map(), delays = [], seen = [], inFlight = { current: false }
  let sequence = 0
  const stop = observeRegisteredCustomerAnalysis({ submissionId: id, inFlight, read, now,
    onStatus: data => { const state = registeredCustomerAnalysisObservationState(data); seen.push(state); return !['idle', 'completed', 'failed'].includes(state) },
    schedule: (callback, delay) => { delays.push(delay); timers.set(++sequence, callback); return sequence },
    clear: timer => timers.delete(timer),
  })
  return { stop, delays, timers, seen, inFlight, next: async () => { const [key, callback] = timers.entries().next().value; timers.delete(key); callback(); await flush() } }
}
test('Registered queued -> processing -> completed uses fast initial observations and stops', async () => {
  const states = ['queued', 'processing', 'completed']
  const h = harness(async () => status(states.shift()))
  await flush(); await h.next(); await h.next()
  assert.deepEqual(h.seen, ['queued', 'processing', 'completed'])
  assert.deepEqual(h.delays, [1500, 500]); assert.equal(h.timers.size, 0)
  h.stop()
})
test('single-file processing includes network time and leaves a gap before the next check', async () => {
  let clock = 0
  const durations = [310, 420, 900, 305, 330, 300, 310]
  const h = harness(async () => {
    clock += durations.shift()
    return status('processing')
  }, () => clock)
  await flush()
  for (let i = 0; i < 6; i++) await h.next()
  assert.deepEqual(h.delays, [190, 150, 150, 195, 170, 200, 4000])
  assert.equal(h.timers.size, 1)
  h.stop()
})
test('long queues return to the ten-second interval', async () => {
  const h = harness(async () => status('queued'))
  await flush(); for (let i=0;i<11;i++) await h.next()
  assert.deepEqual(h.delays, [...Array(6).fill(1500), ...Array(4).fill(4000), 10000, 10000])
  h.stop()
})
test('RPC failures back off 20/40/60/60 seconds and successful status resets failure count', async () => {
  let calls = 0
  const h = harness(async () => { calls++; if (calls !== 5) throw Error('57014'); return status('processing') })
  await flush(); for (let i=0;i<5;i++) await h.next()
  assert.deepEqual(h.delays, [20000, 40000, 60000, 60000, 500, 20000]); h.stop()
})
test('single flight and unmount abort suppress late results and future polls', async () => {
  let resolve, signal, calls = 0
  const h = harness(abort => { calls++; signal = abort; return new Promise(done => { resolve = done }) })
  await flush(); assert.equal(calls,1); assert.equal(h.inFlight.current,true); assert.equal(h.timers.size,0)
  h.stop(); assert.equal(signal.aborted,true); resolve(status('completed')); await flush()
  assert.deepEqual(h.seen,[]); assert.equal(h.timers.size,0); assert.equal(h.inFlight.current,false)
})
test('failed analysis is terminal; malformed or wrong-submission responses fail closed', async () => {
  const h = harness(async () => status('failed')); await flush(); assert.deepEqual(h.seen,['failed']); assert.equal(h.timers.size,0); h.stop()
  assert.equal(parseRegisteredCustomerAnalysisStatus({ ...status('processing'), secret: 'unexpected' }),null)
  const bad = harness(async () => ({ ...status('completed'), submission_id:'00000000-0000-0000-0000-000000700999' })); await flush()
  assert.deepEqual(bad.seen,[]); assert.deepEqual(bad.delays,[20000]); bad.stop()
})
