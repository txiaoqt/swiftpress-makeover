import assert from 'node:assert/strict'
import test from 'node:test'

import type { RefreshController as RefreshControllerType } from './refresh-controller'

// Node's built-in TypeScript runner needs the runtime extension; the app uses bundler resolution.
const { RefreshController } = await import('./refresh-controller' + '.ts') as {
  RefreshController: typeof RefreshControllerType
}

function deferred() {
  let resolve!: () => void
  const promise = new Promise<void>((done) => { resolve = done })
  return { promise, resolve }
}

test('coalesces requests during an active refresh into one trailing execution', async () => {
  const first = deferred()
  const second = deferred()
  let calls = 0
  let running = false
  const controller = new RefreshController(async () => {
    assert.equal(running, false)
    running = true
    calls += 1
    if (calls === 1) await first.promise
    if (calls === 2) await second.promise
    running = false
  }, (error) => { throw error })
  const initial = controller.request()
  const trailing = [controller.request(), controller.request(), controller.request()]
  let trailingSettled = false
  void Promise.all(trailing).then(() => { trailingSettled = true })
  assert.equal(calls, 1)
  first.resolve()
  await first.promise
  await Promise.resolve()
  assert.equal(calls, 2)
  assert.equal(trailingSettled, false)
  second.resolve()
  await Promise.all([initial, ...trailing])
  assert.equal(calls, 2)
})

test('errors and error-handler failures do not strand a trailing request', async () => {
  const first = deferred()
  let calls = 0
  let errors = 0
  const controller = new RefreshController(async () => {
    calls += 1
    if (calls === 1) { await first.promise; throw new Error('refresh failed') }
  }, async () => { errors += 1; throw new Error('reporting failed') })
  const initial = controller.request()
  const trailing = controller.request()
  first.resolve()
  await Promise.all([initial, trailing])
  assert.equal(calls, 2)
  assert.equal(errors, 1)
})

test('disposal aborts the signal, clears trailing work, and ignores later requests', async () => {
  const first = deferred()
  let calls = 0
  let signal: AbortSignal | undefined
  const controller = new RefreshController(async (currentSignal) => {
    signal = currentSignal
    calls += 1
    await first.promise
  }, (error) => { throw error })
  const initial = controller.request()
  const trailing = controller.request()
  controller.dispose()
  await trailing
  assert.equal(signal?.aborted, true)
  first.resolve()
  await initial
  await controller.request()
  assert.equal(calls, 1)
})

test('a failure after disposal does not reach the error handler', async () => {
  const pending = deferred()
  let errors = 0
  const controller = new RefreshController(async () => {
    await pending.promise
    throw new Error('old scope failed')
  }, () => { errors += 1 })
  const active = controller.request()
  controller.dispose()
  pending.resolve()
  await active
  assert.equal(errors, 0)
})

test('a disposed scope cannot publish a pending result when the consumer honors cancellation', async () => {
  const oldResponse = deferred()
  const published: string[] = []
  const oldScope = new RefreshController(async (signal) => {
    await oldResponse.promise
    if (!signal.aborted) published.push('old scope')
  }, (error) => { throw error })
  const pending = oldScope.request()
  oldScope.dispose()
  const newScope = new RefreshController(async (signal) => {
    if (!signal.aborted) published.push('new scope')
  }, (error) => { throw error })
  await newScope.request()
  oldResponse.resolve()
  await pending
  assert.deepEqual(published, ['new scope'])
})
