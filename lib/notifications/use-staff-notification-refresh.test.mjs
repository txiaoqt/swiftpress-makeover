import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

import { RefreshController } from '../sync/refresh-controller.ts'
import { staffNotificationError, staffNotificationScopeKey, staffRefreshSnapshot } from './staff-refresh.ts'

const code = ts.transpileModule(readFileSync(new URL('./use-staff-notification-refresh.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS },
}).outputText
const branch = { role: 'branch_admin', profileId: 'profile-a', branchId: 'branch-a' }
const superAdmin = { role: 'super_admin', profileId: 'profile-b', branchId: null }
const snapshot = (id) => ({ status: 'loaded', notifications: [{ id }], unreadCount: 1 })
const tick = () => new Promise(resolve => setImmediate(resolve))

function deferred() {
  let resolve, reject
  const promise = new Promise((done, fail) => { resolve = done; reject = fail })
  return { promise, resolve, reject }
}

function harness(scope) {
  const initial = { scope, snapshot: snapshot('initial') }
  const slots = []
  const requests = []
  let cursor = 0
  let cleanup
  let controller
  let latest
  const react = {
    startTransition(callback) { callback() },
    useCallback(callback) { return callback },
    useMemo(factory) { return factory() },
    useRef(value) { const index = cursor++; return slots[index] ??= { current: value } },
    useState(value) {
      const index = cursor++
      if (!(index in slots)) slots[index] = value
      return [slots[index], next => { slots[index] = typeof next === 'function' ? next(slots[index]) : next }]
    },
    useEffect(effect) { cursor++; cleanup ??= effect() },
  }
  const loadedModule = { exports: {} }
  const dependencies = {
    react,
    '../../app/notifications/actions': { loadStaffNotificationRefreshAction: role => {
      assert.equal(role, scope.role)
      const request = deferred()
      requests.push(request)
      return request.promise
    } },
    '../sync/use-sync-refresh': { useSyncRefresh: (_key, refresh, onError) => {
      latest = { refresh, onError }
      controller ??= new RefreshController(signal => latest.refresh(signal), error => latest.onError(error))
      return () => controller.request()
    } },
    '../sync/use-private-broadcast-refresh': { usePrivateBroadcastRefresh() { return 'ready' } },
    '../supabase/client': { createClient: () => ({}) },
    './staff-refresh': { staffNotificationError, staffNotificationScopeKey, staffRefreshSnapshot },
  }
  new Function('module', 'exports', 'require', code)(loadedModule, loadedModule.exports, name => {
    assert.ok(name in dependencies, `Unexpected dependency ${name}`)
    return dependencies[name]
  })
  function render() { cursor = 0; return loadedModule.exports.useStaffNotificationRefresh(initial) }
  return { render, requests, unmount() { cleanup?.(); controller?.dispose() } }
}

for (const scope of [branch, superAdmin]) {
  test(`${scope.role} event invalidation refreshes while closed and coalesces rapid events`, async () => {
    const app = harness(scope)
    app.render().invalidate()
    app.render().invalidate()
    app.render().invalidate()
    assert.equal(app.requests.length, 1)
    app.requests[0].resolve({ scope, snapshot: snapshot('event-one') })
    await tick()
    assert.equal(app.requests.length, 2)
    app.render().close()
    app.requests[1].resolve({ scope, snapshot: snapshot('event-two') })
    await tick()
    assert.equal(app.render().snapshot.notifications[0].id, 'event-two')
    app.unmount()
  })
  test(`${scope.role} opening and reopening refreshes, and the newest result wins`, async () => {
    const app = harness(scope)
    app.render().open()
    assert.equal(app.requests.length, 1)
    app.render().close()
    app.render().open()
    assert.equal(app.requests.length, 1, 'second opening is queued behind the first')
    app.requests[0].resolve({ scope, snapshot: snapshot('stale') })
    await tick()
    assert.equal(app.requests.length, 2)
    assert.equal(app.render().snapshot.notifications[0].id, 'initial')
    app.requests[1].resolve({ scope, snapshot: snapshot('newest') })
    await tick()
    assert.equal(app.render().snapshot.notifications[0].id, 'newest')
    app.render().close()
    app.render().open()
    assert.equal(app.requests.length, 3)
    app.requests[2].resolve({ scope, snapshot: snapshot('third') })
    await tick()
    assert.equal(app.render().snapshot.notifications[0].id, 'third')
    app.unmount()
  })
}

test('an in-flight response after unmount cannot replace the initial staff snapshot', async () => {
  const app = harness(branch)
  app.render().open()
  app.unmount()
  app.requests[0].resolve({ scope: branch, snapshot: snapshot('late') })
  await tick()
  assert.equal(app.render().snapshot.notifications[0].id, 'initial')
})

test('mismatched and unauthorized results fail closed in the staff hook', async () => {
  const app = harness(branch)
  app.render().open()
  app.requests[0].resolve({ scope: { ...branch, branchId: 'other' }, snapshot: snapshot('private') })
  await tick()
  assert.deepEqual(app.render().snapshot, staffNotificationError)
  app.render().close()
  app.render().open()
  app.requests[1].reject(new Error('Unauthorized'))
  await tick()
  assert.deepEqual(app.render().snapshot, staffNotificationError)
  app.unmount()
})
