import assert from 'node:assert/strict'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { resolve } from 'node:path'
import { fixture, fixtureLoader, id, root } from './unified-order-fixtures.mjs'

const flush = () => new Promise(resolve => setImmediate(resolve))
const deferred = () => { let resolve, reject; const promise = new Promise((yes, no) => { resolve = yes; reject = no }); return { promise, resolve, reject } }
function harness(role, service, { entries = new Map(), customerId = id(101), readiness, proceed, recover } = {}) {
  const data = fixture(service)
  let slots = [], cursor = 0, effects = [], observer, starts = 0, recoveries = 0, refreshes = 0, stateWrites = 0
  const destinations = []
  const window = { sessionStorage: { getItem: key => entries.get(key) ?? null, setItem: (key, value) => entries.set(key, value), removeItem: key => entries.delete(key) }, setTimeout, clearTimeout, requestAnimationFrame: callback => callback() }
  const react = { ...React,
    useState: initial => { const n = cursor++; if (!(n in slots)) slots[n] = { value: typeof initial === 'function' ? initial() : initial }; return [slots[n].value, value => { stateWrites++; slots[n].value = typeof value === 'function' ? value(slots[n].value) : value }] },
    useRef: initial => { const n = cursor++; return slots[n] ?? (slots[n] = { current: initial }) },
    useCallback: callback => callback,
    useEffect: (callback, deps) => { const n = cursor++, old = slots[n]; if (!old || deps.some((value, i) => value !== old.deps[i])) effects.push(() => { old?.cleanup?.(); slots[n] = { deps, cleanup: callback() } }) },
  }
  const uploader = role === 'registered' ? 'app/order/draft/[submissionId]/registered-customer-file-upload.tsx' : 'app/guest/order/draft/[submissionId]/guest-file-upload.tsx'
  const actions = role === 'registered' ? {
    checkRegisteredCustomerAnalysisServiceReadiness: async () => readiness ? readiness.promise : { status: 'ready' },
    proceedToRegisteredCustomerAnalysis: async () => { starts++; return proceed ? proceed.promise : { status: 'ready' } },
    recoverRegisteredCustomerAnalysis: async () => { recoveries++; return recover ? recover.promise : undefined },
  } : {
    checkGuestAnalysisServiceReadiness: async () => readiness ? readiness.promise : { status: 'ready' },
    proceedToGuestAnalysis: async () => { starts++; return proceed ? proceed.promise : { status: 'ready' } },
    recoverGuestAnalysis: async () => { recoveries++; return recover ? recover.promise : undefined },
  }
  const modules = {
    [resolve(root, 'lib/order/use-analysis-dispatch-recovery.ts')]: { useAnalysisDispatchRecovery: () => false },
    [resolve(root, 'components/order/registered-draft-participation.tsx')]: { useRegisteredDraftLifecycle() {}, useRegisteredDraftWriteTracking: () => false, useRegisteredDraftExclusiveWrites: () => false },
    [resolve(root, 'lib/order/registered-customer-analysis-status.ts')]: { observeRegisteredCustomerAnalysis: options => { observer = options; return () => {} } },
    [resolve(root, 'lib/guest/guest-analysis-observation.ts')]: { createGuestAnalysisObserver: options => { observer = options; return { start() {}, stop() {} } } },
    [resolve(root, role === 'registered' ? 'app/order/draft/[submissionId]/analysis-actions.ts' : 'app/guest/order/draft/[submissionId]/analysis-actions.ts')]: actions,
  }
  const { load } = fixtureLoader(data, { react, reactFile: uploader.split('/').at(-1), modules, router: { refresh: () => refreshes++, replace: path => destinations.push(path) } })
  const Component = load(uploader)[role === 'registered' ? 'RegisteredCustomerFileUpload' : 'GuestFileUpload']
  const policy = load('lib/order/unified-order-state.ts')
  const key = policy.unifiedAnalysisAttemptKey(role, data.context.submission_id, service, policy.unifiedFileSetKey(data.context.files), role === 'registered' ? customerId : '')
  return { window, entries, key, policy, destinations,
    render: () => { cursor = 0; effects = []; const tree = Component({ context: data.context, customerId, unified: true, initialAnalysisState: 'idle', serviceCode: service, canProceedToAnalysis: true, photoReady: false }); effects.splice(0).forEach(run => run()); return renderToStaticMarkup(tree) },
    emit: state => role === 'registered' ? observer.onStatus({ submission_id: data.context.submission_id, files: data.context.files.map(file => ({ file_id: file.id, analysis: state === 'idle' ? null : { status: state } })) }) : observer.onState(state),
    unmount: () => slots.forEach(slot => slot?.cleanup?.()),
    counts: () => ({ starts, recoveries, refreshes, stateWrites }),
  }
}

for (const role of ['registered', 'guest']) for (const service of ['bw_print', 'colored_print', 'book_binding']) {
  test(`${role} ${service}: an old marker cannot supersede verified completion or initiate admission`, async () => {
    const oldWindow = globalThis.window, h = harness(role, service)
    globalThis.window = h.window
    try {
      h.entries.set(h.key, 'pending')
      h.render(); await flush()
      assert.equal(h.counts().starts, 0, 'local idle state cannot start an analysis before a protected observation')
      h.emit('completed'); await flush()
      const html = h.render()
      assert.equal(h.counts().starts, 0)
      assert.equal(h.counts().recoveries, 0)
      assert.equal(h.entries.has(h.key), false)
      assert.doesNotMatch(html, /earlier analysis request|needs recovery|Checking your saved analysis/)
    } finally { h.unmount(); globalThis.window = oldWindow }
  })
}

for (const role of ['registered', 'guest']) {
  test(`${role}: a late failed recovery cannot overwrite a newer successful analysis`, async () => {
    const oldWindow = globalThis.window, recover = deferred(), h = harness(role, 'bw_print', { recover })
    globalThis.window = h.window
    try {
      h.entries.set(h.key, 'pending'); h.render(); h.emit('idle')
      assert.equal(h.counts().recoveries, 1)
      h.emit('completed'); recover.reject(new Error('old request lost its reply')); await flush()
      assert.doesNotMatch(h.render(), /needs recovery|status could not be checked|Checking your saved analysis/)
      assert.equal(h.counts().starts, 0)
    } finally { h.unmount(); globalThis.window = oldWindow }
  })

  for (const outcome of ['ready', 'unavailable']) test(`${role}: a late ${outcome} admission acknowledgement cannot regress completed analysis`, async () => {
    const oldWindow = globalThis.window, proceed = deferred(), h = harness(role, 'bw_print', { proceed })
    globalThis.window = h.window
    try {
      h.render(); h.emit('idle'); await flush(); assert.equal(h.counts().starts, 1)
      h.emit('completed'); proceed.resolve({ status: outcome }); await flush()
      assert.doesNotMatch(h.render(), /Starting analysis|Analysis in progress|needs recovery|could not start|temporarily unavailable/)
    } finally { h.unmount(); globalThis.window = oldWindow }
  })

  test(`${role}: leaving an old page while readiness is pending prevents its later admission`, async () => {
    const oldWindow = globalThis.window, readiness = deferred(), h = harness(role, 'bw_print', { readiness })
    globalThis.window = h.window
    try {
      h.render(); h.emit('idle'); await flush(); h.unmount()
      const previousWrites = h.counts().stateWrites
      readiness.resolve({ status: 'ready' }); await flush()
      assert.equal(h.counts().starts, 0)
      assert.equal(h.counts().stateWrites, previousWrites)
    } finally { globalThis.window = oldWindow }
  })
}

test('registered accounts have distinct markers even for identical synthetic draft/file inputs', () => {
  const a = harness('registered', 'bw_print', { customerId: id(101) })
  const b = harness('registered', 'bw_print', { customerId: id(102), entries: a.entries })
  a.entries.set(a.key, 'pending')
  assert.notEqual(a.key, b.key)
  assert.equal(b.policy.claimUnifiedAnalysis(b.window.sessionStorage, b.key), true)
  assert.equal(b.policy.claimUnifiedAnalysis(a.window.sessionStorage, a.key), false)
})


test('a second account can analyze with the first account marker present and cannot consume that marker', async () => {
  const oldWindow = globalThis.window
  const a = harness('registered', 'bw_print', { customerId: id(101) })
  const b = harness('registered', 'bw_print', { customerId: id(102), entries: a.entries })
  globalThis.window = b.window
  try {
    a.entries.set(a.key, 'pending')
    b.render(); b.emit('idle'); await flush()
    assert.equal(b.counts().starts, 1)
    assert.equal(b.counts().recoveries, 0)
    b.emit('completed'); await flush()
    assert.equal(b.entries.has(b.key), false)
    assert.equal(a.entries.get(a.key), 'pending', 'settling B cannot consume A presentation state')
  } finally { b.unmount(); globalThis.window = oldWindow }
})

test('an authorized legacy Colored semantic reconciliation is preserved instead of declaring completion', async () => {
  const oldWindow = globalThis.window, h = harness('registered', 'colored_print')
  globalThis.window = h.window
  const legacy = h.policy.unifiedAnalysisAttemptKey('registered', id(1), 'colored_print', h.policy.unifiedFileSetKey([{ id: id(2) }]))
  try {
    h.entries.set(legacy, 'reconciliation-pending')
    h.render(); await flush(); h.render(); h.emit('completed')
    assert.equal(h.entries.has(legacy), false)
    assert.equal(h.entries.get(h.key), 'reconciliation-pending')
    assert.equal(h.counts().refreshes, 0)
    assert.match(h.render(), /Analysis recovery is checking your current documents/)
  } finally { h.unmount(); globalThis.window = oldWindow }
})


test('a newer verified completion never suppresses an explicit Guest session-expired result', async () => {
  const oldWindow = globalThis.window, proceed = deferred(), h = harness('guest', 'bw_print', { proceed })
  globalThis.window = h.window
  try {
    h.render(); h.emit('idle'); await flush(); h.emit('completed')
    proceed.resolve({ status: 'expired' }); await flush()
    assert.deepEqual(h.destinations, ['/guest/session-ended'])
  } finally { h.unmount(); globalThis.window = oldWindow }
})


for (const role of ['registered', 'guest']) test(`${role}: verified completion clears a previously displayed analysis-start error`, async () => {
  const oldWindow = globalThis.window, proceed = deferred(), h = harness(role, 'bw_print', { proceed })
  globalThis.window = h.window
  try {
    h.render(); h.emit('idle'); await flush()
    proceed.resolve({ status: 'unavailable' }); await flush()
    assert.match(h.render(), /could not start analysis|temporarily unavailable/)
    h.emit('completed'); await flush()
    assert.doesNotMatch(h.render(), /could not start analysis|temporarily unavailable|needs recovery/)
  } finally { h.unmount(); globalThis.window = oldWindow }
})
