import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const root = new URL('../../', import.meta.url)

function load(path, dependencies) {
  const code = ts.transpileModule(readFileSync(new URL(path, root), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX },
  }).outputText
  const loaded = { exports: {} }
  new Function('module', 'exports', 'require', code)(loaded, loaded.exports, name => {
    assert.ok(name in dependencies, `Unexpected import ${name}`)
    return dependencies[name]
  })
  return loaded.exports
}

const { RefreshController } = load('lib/sync/refresh-controller.ts', {})
function deferred() {
  let resolve, reject
  const promise = new Promise((yes, no) => { resolve = yes; reject = no })
  return { promise, resolve, reject }
}
const flush = async () => { await Promise.resolve(); await Promise.resolve(); await Promise.resolve() }
const snapshot = count => ({ status: 'loaded', notifications: [], unreadCount: count })

function harness(profileId = 'customer-a') {
  const calls = []
  const slots = []
  const effects = []
  let cursor = 0, mounted = true, currentProfile = profileId, initial = snapshot(1)
  let controller, controllerScope, latest
  const same = (a, b) => a?.length === b?.length && a.every((value, i) => Object.is(value, b[i]))
  function slot(factory) { const i = cursor++; if (!(i in slots)) slots[i] = factory(); return [slots[i], i] }
  const react = {
    useState(value) {
      const [state, i] = slot(() => ({ value }))
      return [state.value, update => {
        assert.ok(mounted, 'state update after unmount')
        state.value = typeof update === 'function' ? update(state.value) : update
      }]
    },
    useRef(value) { return slot(() => ({ current: value }))[0] },
    useId() { return slot(() => 'notification-panel')[0] },
    useCallback(callback, deps) {
      const [state] = slot(() => ({ callback, deps }))
      if (!same(state.deps, deps)) { state.callback = callback; state.deps = deps }
      return state.callback
    },
    useEffect(callback, deps) {
      const i = cursor++
      const previous = effects[i]
      if (!previous || !same(previous.deps, deps)) {
        previous?.cleanup?.()
        effects[i] = { deps, callback, pending: true }
      }
    },
    useTransition() { return [false, callback => callback()] },
    startTransition(callback) { callback() },
  }
  const action = () => { const request = deferred(); calls.push(request); return request.promise }
  const { NotificationBell } = load('components/notifications/notification-list.tsx', {
    'react/jsx-runtime': require('react/jsx-runtime'),
    react,
    'next/link': { default: () => null },
    'next/navigation': { useRouter: () => ({ refresh() {} }) },
    '../../app/notifications/actions': { loadCustomerNotificationRefreshAction: action, markNotificationReadAction: async () => ({ status: 'success' }) },
    '../../lib/notifications/types': { notificationHref: () => null },
    '../../lib/notifications/customer-refresh': {
      customerRefreshSnapshot: (id, result) => result.customerId === id ? result.snapshot : { status: 'error', notifications: [], unreadCount: 0 },
    },
    '../../lib/sync/use-sync-refresh': {
      useSyncRefresh(scope, refresh, onError) {
        latest = { refresh, onError }
        if (scope !== controllerScope) {
          controller?.dispose()
          controllerScope = scope
          controller = new RefreshController(signal => latest.refresh(signal), error => latest.onError(error))
        }
        return () => controller.request()
      },
    },
  })
  globalThis.document = { addEventListener() {}, removeEventListener() {} }
  function render() {
    cursor = 0
    const tree = NotificationBell({ profileId: currentProfile, initial })
    for (const effect of effects) if (effect?.pending) { effect.pending = false; effect.cleanup = effect.callback() }
    return tree
  }
  const children = node => Array.isArray(node) ? node.flatMap(children) : node && typeof node === 'object' && 'props' in node ? [node, ...children(node.props.children)] : []
  const find = (tree, predicate) => children(tree).find(predicate)
  const view = () => {
    const tree = render()
    return {
      button: find(tree, element => element.type === 'button' && element.props['aria-label'] === 'Notifications'),
      close: find(tree, element => element.type === 'button' && element.props['aria-label'] === 'Close notifications'),
      panel: find(tree, element => element.type === 'section'),
      count: find(tree, element => element.type?.name === 'NotificationBadge')?.props.count,
      list: find(tree, element => element.type?.name === 'NotificationList'),
    }
  }
  return {
    calls, view,
    switchProfile(id) { currentProfile = id; initial = snapshot(2); return view() },
    unmount() { mounted = false; for (const effect of effects) effect?.cleanup?.(); controller?.dispose() },
  }
}

test('close and reopen queues a fresh request; only its result publishes and clears loading', async () => {
  const app = harness()
  app.view().button.props.onClick()
  assert.equal(app.calls.length, 1)
  app.view().close.props.onClick()
  app.view().button.props.onClick()
  assert.equal(app.calls.length, 1, 'second opening is queued behind request A')
  assert.equal(app.view().panel.props['aria-busy'], true)
  app.calls[0].resolve({ customerId: 'customer-a', snapshot: snapshot(9) })
  await flush()
  assert.equal(app.calls.length, 2, 'controller starts trailing request B')
  assert.equal(app.view().count, 1, 'request A cannot publish into B')
  assert.equal(app.view().panel.props['aria-busy'], true, 'A cannot clear B loading')
  app.calls[1].resolve({ customerId: 'customer-a', snapshot: snapshot(7) })
  await flush()
  assert.equal(app.view().count, 7)
  assert.equal(app.view().panel.props['aria-busy'], false)
  app.unmount()
})

test('current error is safe; an old error cannot overwrite a later opening', async () => {
  const app = harness()
  app.view().button.props.onClick()
  app.calls[0].reject(new Error('unavailable'))
  await flush()
  assert.equal(app.view().list.props.snapshot.status, 'error')
  assert.equal(app.view().panel.props['aria-busy'], false)
  app.view().close.props.onClick()
  app.view().button.props.onClick()
  app.view().close.props.onClick()
  app.view().button.props.onClick()
  app.calls[1].reject(new Error('old'))
  await flush()
  assert.equal(app.calls.length, 3)
  assert.equal(app.view().panel.props['aria-busy'], true)
  app.calls[2].resolve({ customerId: 'customer-a', snapshot: snapshot(4) })
  await flush()
  assert.equal(app.view().count, 4)
  app.unmount()
})

test('unmount aborts an outstanding request without publishing', async () => {
  const app = harness()
  app.view().button.props.onClick()
  app.unmount()
  app.calls[0].resolve({ customerId: 'customer-a', snapshot: snapshot(8) })
  await flush()
})

test('profile switch and mismatched server identity never display another customer snapshot', async () => {
  const app = harness()
  app.view().button.props.onClick()
  assert.equal(app.switchProfile('customer-b').count, 2)
  app.calls[0].resolve({ customerId: 'customer-a', snapshot: snapshot(8) })
  await flush()
  assert.equal(app.view().count, 2)
  app.view().close.props.onClick()
  app.view().button.props.onClick()
  app.calls[1].resolve({ customerId: 'customer-a', snapshot: snapshot(8) })
  await flush()
  assert.equal(app.view().count, 0)
  assert.equal(app.view().list.props.snapshot.status, 'error')
  app.unmount()
})
