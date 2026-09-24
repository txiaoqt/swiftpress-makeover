import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const require = createRequire(import.meta.url)
const ts = require('typescript')
const source = readFileSync(new URL('./guest-analysis-observation.ts', import.meta.url), 'utf8')
const exports = {}
vm.runInNewContext(ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText, { exports, require, AbortController, setTimeout, clearTimeout })

test('aggregate state is failed-first and requires all files for completion', () => {
  const base = { submission_id: 'x', service_code: 'bw_print' }
  const file = (status) => ({ analysis: status ? { status } : null })
  assert.equal(exports.guestAnalysisObservationState({ ...base, files: [file('completed'), file('failed')] }), 'failed')
  assert.equal(exports.guestAnalysisObservationState({ ...base, files: [file('completed'), file('completed')] }), 'completed')
  assert.equal(exports.guestAnalysisObservationState({ ...base, files: [file('queued'), file('processing')] }), 'processing')
  assert.equal(exports.guestAnalysisObservationState({ ...base, files: [file('queued')] }), 'queued')
  assert.equal(exports.guestAnalysisObservationState({ ...base, files: [file(null)] }), 'idle')
})

test('observer allows one request in flight and recursively schedules after settlement', async () => {
  let resolveRead
  let reads = 0
  const scheduled = []
  const observer = exports.createGuestAnalysisObserver({
    readStatus: () => { reads++; return new Promise((resolve) => { resolveRead = resolve }) },
    onState: () => {}, onCompleted: () => {}, onExpired: () => {},
    schedule: (callback) => { scheduled.push(callback); return scheduled.length },
    cancel: () => {},
  })
  observer.start(); observer.start()
  assert.equal(reads, 1)
  assert.equal(observer.isInFlight(), true)
  assert.equal(scheduled.length, 0)
  resolveRead({ state: 'queued' })
  await new Promise((resolve) => setImmediate(resolve))
  assert.equal(observer.isInFlight(), false)
  assert.equal(scheduled.length, 1)
  scheduled.shift()()
  assert.equal(reads, 2)
  observer.stop()
})

test('active then completed navigates once, while initial completed only exposes state', async () => {
  const states = []
  let navigations = 0
  const queue = [{ state: 'processing' }, { state: 'completed' }]
  const scheduled = []
  const active = exports.createGuestAnalysisObserver({
    readStatus: async () => queue.shift(), onState: (state) => states.push(state),
    onCompleted: () => { navigations++ }, onExpired: () => {},
    schedule: (callback) => { scheduled.push(callback); return scheduled.length }, cancel: () => {},
  })
  active.start(); await new Promise((resolve) => setImmediate(resolve))
  scheduled.shift()(); await new Promise((resolve) => setImmediate(resolve))
  assert.deepEqual(states, ['processing', 'completed'])
  assert.equal(navigations, 1)
  assert.equal(active.hasStartedNavigation(), true)

  let initialNavigation = 0
  const initialStates = []
  const completed = exports.createGuestAnalysisObserver({
    readStatus: async () => ({ state: 'completed' }), onState: (state) => initialStates.push(state),
    onCompleted: () => { initialNavigation++ }, onExpired: () => {},
  })
  completed.start(); await new Promise((resolve) => setImmediate(resolve))
  assert.deepEqual(initialStates, ['completed'])
  assert.equal(initialNavigation, 0)
})

test('failed and expired stop; unmount aborts; browser storage is absent', async () => {
  let expired = 0
  const failed = exports.createGuestAnalysisObserver({
    readStatus: async () => ({ state: 'failed' }), onState: () => {}, onCompleted: () => {}, onExpired: () => {},
  })
  failed.start(); await new Promise((resolve) => setImmediate(resolve))
  assert.equal(failed.isInFlight(), false)
  const expiry = exports.createGuestAnalysisObserver({
    readStatus: async () => ({ state: 'expired' }), onState: () => {}, onCompleted: () => {}, onExpired: () => { expired++ },
  })
  expiry.start(); await new Promise((resolve) => setImmediate(resolve))
  assert.equal(expired, 1)
  let signal
  const pending = exports.createGuestAnalysisObserver({
    readStatus: (value) => { signal = value; return new Promise(() => {}) }, onState: () => {}, onCompleted: () => {}, onExpired: () => {},
  })
  pending.start(); pending.stop()
  assert.equal(signal.aborted, true)
  assert.doesNotMatch(source, /localStorage|sessionStorage|p_access_token|guest.*token/i)
})
