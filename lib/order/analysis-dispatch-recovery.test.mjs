import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
const module = { exports: {} }
const source = readFileSync(new URL('./analysis-dispatch-recovery.ts', import.meta.url), 'utf8')
new Function('exports', ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText)(module.exports)
const { scheduleAnalysisDispatchRetry } = module.exports

test('a request schedules one check at exactly 30 seconds and never reschedules', async () => {
  const scheduled = []; let calls = 0
  scheduleAnalysisDispatchRetry({ recover: async () => { calls++ },
    schedule: (callback, delay) => { scheduled.push({ callback, delay }); return 1 }, cancel: () => {} })
  assert.equal(scheduled.length, 1)
  assert.equal(scheduled[0].delay, 30_000)
  assert.equal(calls, 0)
  scheduled[0].callback(); await Promise.resolve()
  assert.equal(calls, 1)
  assert.equal(scheduled.length, 1)
})

test('browser departure cancels the request check and prevents later callback work', () => {
  let callback; let canceled; let calls = 0
  const stop = scheduleAnalysisDispatchRetry({ recover: async () => { calls++ },
    schedule: (cb) => { callback = cb; return 7 }, cancel: (id) => { canceled = id } })
  stop(); callback()
  assert.equal(canceled, 7)
  assert.equal(calls, 0)
})

test('a failed conditional recovery does not schedule another timer', async () => {
  const callbacks = []; let calls = 0
  scheduleAnalysisDispatchRetry({ recover: async () => { calls++; throw new Error('unavailable') },
    schedule: (cb) => { callbacks.push(cb); return 1 }, cancel: () => {} })
  callbacks[0](); await Promise.resolve(); await Promise.resolve()
  assert.equal(calls, 1)
  assert.equal(callbacks.length, 1)
})
