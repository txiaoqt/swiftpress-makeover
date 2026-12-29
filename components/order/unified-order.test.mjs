import assert from 'node:assert/strict'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { resolve } from 'node:path'
import { readFileSync } from 'node:fs'
import { fixture, fixtureLoader, id, labels, renderDraft, root } from './unified-order-fixtures.mjs'

for (const service of ['photo_print', 'tarpaulin_printing']) {
  test(`${service}: pending validation never offers unsupported document configuration`, () => {
    const { load } = fixtureLoader(fixture(service))
    const Pending = load('components/order/unified-order-workflow.tsx').UnifiedPendingPreferences
    const html = renderToStaticMarkup(React.createElement(Pending, { service }))
    assert.match(html, service === 'photo_print' ? /Photo Print Options/ : /Tarpaulin Details/)
    assert.match(html, /Add a file to continue/)
    assert.doesNotMatch(html, /Paper Size|Increase copies|Available after analysis|<input|<select|<button/)
  })
}

test('empty Manual Photo retains its numbered configuration section without document controls', () => {
  const { load } = fixtureLoader(fixture('photo_print'))
  const Workspace = load('components/staff/manual-operational-workspace.tsx').ManualOperationalWorkspace
  const html = renderToStaticMarkup(React.createElement(Workspace, {
    draft: { id: id(1), serviceCode: 'photo_print', status: 'draft', createdAt: '2026-11-14T00:00:00Z', initiatingBranchAdminId: id(4), configurationLockedAt: null },
    files: [], initialCost: null, initialReview: null,
  }))
  assert.match(html, /File Intake/)
  assert.match(html, /Photo Print Options/)
  assert.match(html, /Cost Summary/)
  assert.doesNotMatch(html, /Paper Size|Available after analysis/)
  assert.match(html, /disabled=""[^>]*>Lock &amp; Proceed/)
})

test('explicit Photo Save validates selection, clears successful progress and preserves legacy validation', async () => {
  for (const unified of [false, true]) {
    const data = fixture('photo_print'), updates = []
    data.configuration.selected_option_code = null
    const context = unified ? { frozen: false, invalidate() {}, start() {}, finish() {}, saved() {} } : null
    const mockReact = { ...React, useState: initial => [initial, value => updates.push(value)], useRef: initial => ({ current: initial }), useEffect() {}, useTransition: () => [false, callback => callback()] }
    const { load } = fixtureLoader(data, {
      reactFile: 'photo-print-setup.tsx', react: mockReact,
      modules: { [resolve(root, 'components/order/unified-order-workflow.tsx')]: { useUnifiedOrder: () => context } },
    })
    const tree = load('app/order/draft/[submissionId]/photo-print-setup.tsx').PhotoPrintSetup({ configuration: data.configuration, showPricing: false })
    const findForm = element => {
      if (!React.isValidElement(element)) return null
      if (element.type === 'form') return element
      return React.Children.toArray(element.props.children).map(findForm).find(Boolean)
    }
    let prevented = false
    findForm(tree).props.onSubmit({ preventDefault: () => { prevented = true } })
    assert.equal(prevented, true)
    assert.equal(updates.some(value => typeof value === 'string' && value.includes('Choose an option')), true)
  }
  const data = fixture('photo_print'), updates = [], slots = [], refs = []
  let saved = 0, cursor = 0, refCursor = 0, transitions = 0, requests = 0
  const { load } = fixtureLoader(data, {
    reactFile: 'photo-print-setup.tsx',
    react: { ...React, useState: initial => { const index = cursor++; if (!(index in slots)) slots[index] = initial; return [slots[index], value => { slots[index] = value; updates.push(value) }] }, useRef: initial => { const index = refCursor++; return refs[index] ?? (refs[index] = { current: initial }) }, useEffect() {}, useTransition: () => [false, callback => { transitions++; callback() }] },
    modules: {
      [resolve(root, 'components/order/unified-order-workflow.tsx')]: { useUnifiedOrder: () => ({ start() {}, finish() {}, saved() { saved++ } }) },
      [resolve(root, 'app/order/draft/[submissionId]/photo-actions.ts')]: { savePhotoConfiguration: async () => { requests++; return { status: 'success', reviewPath: '/existing-review' } } },
    },
  })
  const form = load('app/order/draft/[submissionId]/photo-print-setup.tsx').PhotoPrintSetup({ configuration: data.configuration, showPricing: false })
  form.props.onSubmit({ preventDefault() {} })
  form.props.onSubmit({ preventDefault() {} })
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(requests, 1, 'inline pending guard rejects duplicate automatic submissions')
  assert.equal(transitions, 0, 'inline refresh must not be nested inside an additional form transition')
  assert.ok(updates.some(value => typeof value === 'string' && value.includes('Saving')))
  cursor = 0; refCursor = 0
  const completed = load('app/order/draft/[submissionId]/photo-print-setup.tsx').PhotoPrintSetup({ configuration: data.configuration, showPricing: false })
  assert.equal(saved, 1, 'accepted action refreshes exactly once')
  assert.doesNotMatch(renderToStaticMarkup(completed), /Calculating the authoritative Photo Print price/, 'settled inline form must not display an in-flight progress notice')
})

for (const role of ['registered', 'guest']) {
  for (const service of Object.keys(labels).filter(service => role === 'registered' || service !== 'tarpaulin_printing')) {
    test(`${role} ${service}: real form composes with intake, pending/current costs and payment gating`, async () => {
      const { html, calls } = await renderDraft(role, fixture(service))
      assert.match(html, /Order Setup/)
      assert.match(html, /Itemized Cost/)
      assert.match(html, /Proceed to Payment/)
      assert.match(html, service === 'photo_print' ? /Photo Print/ : service === 'tarpaulin_printing' ? /Tarpaulin Details/ : /Paper Size/)
      assert.ok(calls.includes(`${role === 'guest' ? 'get_guest' : 'get_registered_customer'}_${service === 'tarpaulin_printing' ? 'tarpaulin' : service}_${['bw_print','colored_print','book_binding'].includes(service) ? 'preferences' : 'configuration'}`))
      assert.doesNotMatch(html, /Proceed to Analysis|Continue to Configuration/)
      if (['bw_print','colored_print','book_binding'].includes(service)) {
        assert.match(html, /Your order cost will appear here/)
        assert.doesNotMatch(html, /Synthetic authoritative line/)
      } else assert.match(html, /Synthetic authoritative line/)
    })
  }
}

for (const service of ['bw_print', 'colored_print', 'book_binding', 'photo_print']) {
  test(`manual ${service}: shared staging and real service controls retain protected save boundary`, () => {
    const data = fixture(service)
    const { load } = fixtureLoader(data)
    const Form = load('components/staff/manual-configuration-form.tsx').ManualConfigurationForm
    const html = renderToStaticMarkup(React.createElement(Form, { configuration: { ...data.configuration, finishing_availability: null }, pages: [{ file_id: id(2), page_number: 1, is_blank: false }], onSaved() {}, onBack() {}, onPendingChange() {}, onDirty() {} }))
    assert.match(html, />Save<\/button>/)
    assert.match(html, service === 'photo_print' ? /Photo option/ : /Paper Size/)
    assert.doesNotMatch(html, /Print Sides|pages-to-print/)
  })
}

for (const role of ['registered', 'guest']) {
  test(`${role}: analysis pending exposes savable preferences without invoking cost reads`, async () => {
    const { html, calls } = await renderDraft(role, fixture('bw_print', 'processing'))
    assert.match(html, /Print Preferences/)
    assert.match(html, /Your order cost will appear here/)
    assert.doesNotMatch(html, /Synthetic authoritative line/)
    assert.ok(calls.some(call => call.endsWith('_preferences')))
    assert.ok(!calls.some(call => call.includes('_cost_')))
    assert.match(html, role === 'guest' ? /<fieldset disabled="">[\s\S]*Proceed to Payment/ : /disabled=""[^>]*>Proceed to Payment/)
  })
  test(`${role}: a quotation for a different file set fails closed`, async () => {
    const data = fixture()
    data.quote.files = [{ ...data.file, id: id(99) }]
    const { html } = await renderDraft(role, data)
    assert.match(html, /Refresh order/)
    assert.doesNotMatch(html, /Synthetic authoritative line/)
    assert.match(html, role === 'guest' ? /<fieldset disabled="">[\s\S]*Proceed to Payment/ : /disabled=""[^>]*>Proceed to Payment/)
  })
  test(`${role}: inconsistent supplied line totals fail closed`, async () => {
    const data = fixture()
    data.quote.total_amount = 100
    await assert.rejects(renderDraft(role, data), /inconsistent.*totals/i)
  })
  test(`${role}: a quotation for older preferences cannot become payable`, async () => {
    const data = fixture()
    data.quote.quantity = 3
    const { html } = await renderDraft(role, data)
    assert.match(html, /current quotation could not be verified/)
    assert.doesNotMatch(html, /Synthetic authoritative line/)
    assert.match(html, role === 'guest' ? /<fieldset disabled="">[\s\S]*Proceed to Payment/ : /disabled=""[^>]*>Proceed to Payment/)
  })
  test(`${role}: locked quotation resumes the existing payment destination`, async () => {
    const data = fixture()
    data.quote.is_locked = true
    data.quote.status = 'payment_pending'
    await assert.rejects(renderDraft(role, data), new RegExp(`REDIRECT:/${role === 'guest' ? 'guest/' : ''}order/draft/${id(1)}/payment`))
  })
}

test('Photo and Tarpaulin quotations must match their current service selections', async () => {
  const photo = fixture('photo_print')
  photo.quote.photo_configuration.option_code = 'older_option'
  const { html: photoHtml } = await renderDraft('registered', photo)
  assert.doesNotMatch(photoHtml, /Current quote|Synthetic authoritative line/)
  assert.match(photoHtml, /Total Amount<\/span><span>\u2014<\/span>/)
  assert.match(photoHtml, /disabled=""[^>]*>Proceed to Payment/)
  assert.match(photoHtml, /current quotation could not be verified/)
  const tarpaulin = fixture('tarpaulin_printing')
  tarpaulin.quote.configuration.requested_width_ft = 3
  const { html: tarpaulinHtml } = await renderDraft('registered', tarpaulin)
  assert.doesNotMatch(tarpaulinHtml, /Current quote|Synthetic authoritative line/)
  assert.match(tarpaulinHtml, /Total Amount<\/span><span>\u2014<\/span>/)
  assert.match(tarpaulinHtml, /disabled=""[^>]*>Proceed to Payment/)
  assert.match(tarpaulinHtml, /current quotation could not be verified/)
})

for (const failed of [false, true]) test(`the final Registered CTA freezes editing and rejects duplicate lock clicks (${failed ? 'uncertain result' : 'success'})`, async () => {
  let starts = 0, locks = 0, pushes = 0
  const states = [], refs = []
  let stateIndex = 0, refIndex = 0
  const mockReact = { ...React, useContext: () => ({ current: true, frozen: false, start: () => starts++ }),
    useState: initial => { const index = stateIndex++; states[index] = initial; return [initial, value => { states[index] = value }] },
    useRef: initial => { const index = refIndex++; return refs[index] ?? (refs[index] = { current: initial }) },
  }
  const { load } = fixtureLoader(fixture(), { react: mockReact, router: { push: () => pushes++ }, modules: {
    [resolve(root, 'app/order/draft/[submissionId]/review/actions.ts')]: { proceedBookBindingSubmission: async () => { locks++; if (failed) throw new Error('Lost response'); return { status: 'success', paymentPath: '/synthetic-payment' } } },
  } })
  const tree = load('components/order/unified-order-workflow.tsx').UnifiedOrderCost({ payable: true, submissionId: id(1), service: 'bw_print', children: null })
  const button = tree.props.children[1].props.children[0]
  button.props.onClick(); button.props.onClick()
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(starts, 1); assert.equal(locks, 1); assert.equal(pushes, failed ? 0 : 1)
  assert.equal(states[0], true)
  if (failed) assert.match(states[1], /could not be confirmed/)
})

test('uncertain analysis admission cannot resubmit on rerender/remount; a second file has a distinct identity', () => {
  const { load } = fixtureLoader(fixture())
  const { claimUnifiedAnalysis, unifiedAnalysisAttemptKey, unifiedFileSetKey } = load('lib/order/unified-order-state.ts')
  const entries = new Map()
  const storage = { getItem: key => entries.get(key) ?? null, setItem: (key, value) => entries.set(key, value) }
  const key = unifiedAnalysisAttemptKey('registered', id(1), 'bw_print', unifiedFileSetKey([{ id: id(2) }]))
  assert.equal(claimUnifiedAnalysis(storage, key), true)
  assert.equal(claimUnifiedAnalysis(storage, key), false)
  assert.equal(claimUnifiedAnalysis(storage, key), false)
  const next = unifiedAnalysisAttemptKey('registered', id(1), 'bw_print', unifiedFileSetKey([{ id: id(2) }, { id: id(5) }]))
  assert.equal(claimUnifiedAnalysis(storage, next), true)
  assert.equal(unifiedFileSetKey([{ id: id(2) }, { id: id(5) }]), unifiedFileSetKey([{ id: id(5) }, { id: id(2) }]))
  assert.notEqual(key, unifiedAnalysisAttemptKey('guest', id(1), 'bw_print', unifiedFileSetKey([{ id: id(2) }])))
  assert.deepEqual([...entries.values()], ['pending', 'pending'])
})

test('an old server render cannot clear newer edits; only a post-save refresh admits its quotation', () => {
  const slots = [], ref = {}
  let cursor = 0
  let refreshes = 0
  const mockReact = { ...React,
    useState: initial => { const index = cursor++; if (!(index in slots)) slots[index] = initial; return [slots[index], value => { slots[index] = typeof value === 'function' ? value(slots[index]) : value }] },
    useRef: () => ref, useLayoutEffect: callback => callback(),
    useTransition: () => [false, callback => callback()], useEffect() {},
  }
  const { load } = fixtureLoader(fixture(), { react: mockReact, router: { refresh: () => refreshes++ } })
  const Component = load('components/order/unified-order-workflow.tsx').LegacyUnifiedOrderWorkflow
  const render = (revision, props) => { cursor = 0; return Component({ revision, ...props, children: null }).props.value }
  let state = render('read-1')
  assert.equal(state.current, true)
  state.invalidate()
  state = render('read-2')
  assert.equal(state.current, false)
  state.start()
  state = render('read-2')
  assert.equal(state.frozen, true)
  state.saved(); state.finish()
  state = render('read-2')
  assert.equal(state.current, false)
  assert.equal(state.frozen, true)
  assert.equal(refreshes, 1)
  state = render('read-3')
  assert.equal(state.current, true)
  assert.equal(state.frozen, false)
  state.invalidate()
  assert.equal(render('read-4').current, false)
  const scope = { submissionId: 'id', service: 'bw_print', context: { branch: 'b', files: 'f' } }
  const props = { scope, autosave: true }
  const quote = { ...scope.context, submissionId: 'id', service: 'bw_print', verified: true }
  const old = render('read-4', props)
  state = render('read-5', props)
  assert.equal(old.acceptQuote(quote), false)
  for (const mismatch of [{verified:false}, {files:'old'}, {branch:'other'}, {submissionId:'other'}, {service:'colored_print'}]) {
    assert.equal(state.acceptQuote({ ...quote, ...mismatch }), false)
  }
  assert.equal(render('read-5', props).current, false)
  assert.equal(state.acceptQuote(quote), true)
  state = render('read-5', props)
  assert.equal(state.current, true)
  assert.equal(state.preview, quote)
  state.invalidate()
  assert.equal(render('read-5', props).current, false)
  assert.equal(render('read-6', props).preview, undefined)
  assert.equal(refreshes, 1)
})

test('document explicit Save never submits on mount or preference clicks', () => {
  const timers = new Map()
  const effects = []
  let serial = 0, invalidations = 0, submissions = 0
  const originalSet = globalThis.setTimeout, originalClear = globalThis.clearTimeout
  globalThis.setTimeout = callback => { timers.set(++serial, callback); return serial }
  globalThis.clearTimeout = key => timers.delete(key)
  try {
    const rootRef = { current: null }
    const refs = [rootRef, { current: null }, { current: false }, { current: false }]
    let refIndex = 0
    const react = {
      ...React,
      useCallback: callback => callback,
      useContext: () => ({ invalidate: () => invalidations++, frozen: false }),
      useRef: initial => refs[refIndex++] ?? { current: initial },
      useEffect: callback => effects.push(callback),
      useLayoutEffect: callback => callback(),
    }
    const { load } = fixtureLoader(fixture(), { react })
    const tree = load('components/order/unified-order-workflow.tsx').UnifiedAutoConfiguration({ children: null, explicitSave: true })
    rootRef.current = { disabled: false, querySelector: () => ({ checkValidity: () => true, requestSubmit: () => submissions++ }) }
    for (const effect of effects) effect()
    for (let i = 0; i < 8; i++) tree.props.onChangeCapture()
    tree.props.onClickCapture({ target: { closest: () => ({ type: 'button', closest: () => ({}) }) } })
    assert.equal(invalidations, 9)
    assert.equal(timers.size, 0, 'editing document preferences must not schedule an autosave')
    assert.equal(submissions, 0)
    tree.props.onSubmitCapture()
    assert.equal(submissions, 0, 'only an actual Save button submits the form')
  } finally { globalThis.setTimeout = originalSet; globalThis.clearTimeout = originalClear }
})

test('typing cancels the initial automatic save and debounces to one valid submission; cleanup cancels work', () => {
  const timers = new Map()
  const effects = []
  let serial = 0, invalidations = 0, submissions = 0, valid = true
  const oldSet = globalThis.setTimeout, oldClear = globalThis.clearTimeout
  globalThis.setTimeout = callback => { timers.set(++serial, callback); return serial }
  globalThis.clearTimeout = key => timers.delete(key)
  try {
    const rootRef = { current: null }, timerRef = { current: null }, unsentRef = { current: false }
    let refIndex = 0
    const mockReact = { ...React, useCallback: callback => callback, useContext: () => ({ invalidate: () => invalidations++, frozen: false }), useRef: initial => [rootRef, timerRef, unsentRef][refIndex++] ?? { current: initial }, useEffect: callback => effects.push(callback), useLayoutEffect: callback => callback() }
    const { load } = fixtureLoader(fixture(), { react: mockReact })
    const element = load('components/order/unified-order-workflow.tsx').UnifiedAutoConfiguration({ children: null })
    rootRef.current = { disabled: false, querySelector: () => ({ checkValidity: () => valid, requestSubmit: () => submissions++ }) }
    const cleanup = effects[0]()
    for (let index = 0; index < 12; index++) element.props.onChangeCapture()
    assert.equal(timers.size, 1)
    assert.equal(invalidations, 12)
    const fire = () => { const [key, callback] = timers.entries().next().value; timers.delete(key); callback() }
    fire(); assert.equal(submissions, 1)
    valid = false; element.props.onChangeCapture(); fire(); assert.equal(submissions, 1)
    valid = true; element.props.onChangeCapture(); cleanup(); assert.equal(timers.size, 0)
  } finally { globalThis.setTimeout = oldSet; globalThis.clearTimeout = oldClear }
})

test('registered all-AFA validation handoff checks the fresh file set and offers a usable Retry action', () => {
  const source = readFileSync(resolve(root, 'app/order/draft/[submissionId]/registered-customer-file-upload.tsx'), 'utf8')
  assert.match(source, /documentValidated = unified && isUnifiedDocumentService\(context\.service_code\) && result\.status === 'valid'/)
  assert.match(source, /startDocumentAnalysisAfterValidationRef\.current\?\.\(validatedFiles\)/)
  assert.match(source, /get_registered_customer_upload_context/)
  assert.match(source, /files = fresh\.files[\s\S]*startUnifiedDocumentAnalysis\(files\)/)
  assert.match(source, /statusMessage\.includes\('Retry analysis'\)/)
})

for (const role of ['registered', 'guest']) for (const service of ['bw_print', 'colored_print', 'book_binding']) test(`${role} ${service}: automatic analysis starts once, preserves uncertain remounts and admits a later file set`, async () => {
  const oldWindow = globalThis.window
  const entries = new Map()
  globalThis.window = { sessionStorage: { getItem: key => entries.get(key) ?? null, setItem: (key, value) => entries.set(key, value), removeItem: key => entries.delete(key) }, requestAnimationFrame: callback => callback(), setTimeout, clearTimeout }
  try {
    let slots = [], cursor = 0, effects = [], observer, requests = 0, refreshes = 0
    const recovery = []
    const mockReact = { ...React,
      useState: initial => { const index = cursor++; if (!(index in slots)) slots[index] = typeof initial === 'function' ? initial() : initial; return [slots[index], value => { slots[index] = typeof value === 'function' ? value(slots[index]) : value }] },
      useRef: initial => { const index = cursor++; return slots[index] ?? (slots[index] = { current: initial }) },
      useEffect: callback => effects.push(callback), useCallback: callback => callback,
    }
    const serviceActions = role === 'registered' ? {
      checkRegisteredCustomerAnalysisServiceReadiness: async () => ({ status: 'ready' }), proceedToRegisteredCustomerAnalysis: async () => { requests++; return { status: 'ready' } }, recoverRegisteredCustomerAnalysis() {},
    } : { checkGuestAnalysisServiceReadiness: async () => ({ status: 'ready' }), proceedToGuestAnalysis: async () => { requests++; return { status: 'ready' } }, recoverGuestAnalysis() {} }
    const uploader = role === 'registered' ? 'app/order/draft/[submissionId]/registered-customer-file-upload.tsx' : 'app/guest/order/draft/[submissionId]/guest-file-upload.tsx'
    const modules = {
      [resolve(root, 'lib/order/use-analysis-dispatch-recovery.ts')]: { useAnalysisDispatchRecovery: (_id, pending) => recovery.push(pending) },
      [resolve(root, 'components/order/registered-draft-participation.tsx')]: { useRegisteredDraftLifecycle: () => false, useRegisteredDraftWriteTracking: () => false, useRegisteredDraftExclusiveWrites: () => false },
      [resolve(root, 'lib/order/registered-customer-analysis-status.ts')]: { observeRegisteredCustomerAnalysis: options => { observer = options; return () => {} } },
      [resolve(root, 'lib/guest/guest-analysis-observation.ts')]: { createGuestAnalysisObserver: options => { observer = options; return { start() {}, stop() {} } } },
      [resolve(root, role === 'registered' ? 'app/order/draft/[submissionId]/analysis-actions.ts' : 'app/guest/order/draft/[submissionId]/analysis-actions.ts')]: serviceActions,
    }
    const { load } = fixtureLoader(fixture(service), { react: mockReact, reactFile: uploader.split('/').at(-1), modules, router: { refresh: () => refreshes++ } })
    const Component = load(uploader)[role === 'registered' ? 'RegisteredCustomerFileUpload' : 'GuestFileUpload']
    const context = fixture(service).context
    const render = () => { cursor = 0; effects = []; Component({ context, unified: true, serviceCode: service, canProceedToAnalysis: true, photoReady: false }); effects.at(-1)() }
    const idle = () => role === 'registered' ? observer.onStatus({ submission_id: id(1), files: context.files.map(file => ({ file_id: file.id, analysis: null })) }) : observer.onState('idle')
    render(); idle(); idle()
    await new Promise(resolve => setImmediate(resolve))
    assert.equal(requests, 1)
    render(); idle(); await new Promise(resolve => setImmediate(resolve)); assert.equal(requests, 1)
    slots = []; render(); idle(); await new Promise(resolve => setImmediate(resolve)); assert.equal(requests, 1)
    context.files = [...context.files, { ...context.files[0], id: id(5), file_sequence: 2 }]
    slots = []; render(); idle(); await new Promise(resolve => setImmediate(resolve)); assert.equal(requests, 2)
    const completed = () => role === 'registered' ? observer.onStatus({ submission_id: id(1),
      files: context.files.map(file => ({ file_id: file.id, analysis: { status: 'completed' } })) }) : observer.onState('completed')
    completed(); const previousRefreshes = refreshes
    render(); completed(); assert.equal(refreshes, previousRefreshes)
    // Keep component state across a route refresh, then add another file. A
    // retained browser marker must not keep the previous completion gate armed.
    context.files = [...context.files, { ...context.files[0], id: id(6), file_sequence: 3 }]
    const policy = load('lib/order/unified-order-state.ts')
    entries.set(policy.unifiedAnalysisAttemptKey(role, context.submission_id, service, policy.unifiedFileSetKey(context.files)), 'pending')
    render(); idle(); render()
    assert.equal(recovery.at(-1), true)
    assert.equal(requests, 2)
    completed(); assert.equal(refreshes, previousRefreshes + 1)
  } finally { globalThis.window = oldWindow }
})


test('Tarpaulin selections survive an unavailable-file workflow transition and clear only after Save', () => {
  const slots = []
  let cursor = 0
  const mockReact = {
    ...React,
    useState(initial) {
      const index = cursor++
      if (!(index in slots)) slots[index] = initial
      return [slots[index], value => { slots[index] = typeof value === 'function' ? value(slots[index]) : value }]
    },
    useCallback: callback => callback,
  }
  const { load } = fixtureLoader(fixture('tarpaulin_printing'), { react: mockReact })
  const Wrapper = load('components/order/unified-order-workflow.tsx').UnifiedOrderWorkflow
  const render = tarpaulin => {
    cursor = 0
    return Wrapper({ children: null, revision: 'stable', tarpaulin })
  }
  const options = { sizeId: id(8), materialId: id(9), quantity: 3, landscape: true,
    layout: false, instructions: '', eyelets: 'four_corner_eyelets', hemming: true }
  render(null).props.staging.stageTarpaulin(options)
  const restored = render({ scope: 'draft:branch:file-B', configuration: null, quotation: null })
  assert.deepEqual(restored.props.staging.tarpaulinDraft, options)
  restored.props.staging.clearTarpaulin()
  assert.equal(render(null).props.staging.tarpaulinDraft, null)
})

test('Photo reconciliation requires latest intent, scoped authoritative data and a post-save read even with unchanged revision', () => {
  const slots = [], refs = [], callbacks = [], effects = []
  let cursor = 0, refCursor = 0, callbackCursor = 0, refreshes = 0, authority
  const mock = { ...React,
    useState(initial) { const i = cursor++; if (!(i in slots)) slots[i] = initial; return [slots[i], value => { slots[i] = typeof value === 'function' ? value(slots[i]) : value }] },
    useRef(initial) { const i = refCursor++; return refs[i] ?? (refs[i] = { current: initial }) },
    useCallback(fn) { const i = callbackCursor++; return callbacks[i] ?? (callbacks[i] = fn) },
    useEffect() {}, useLayoutEffect(fn) { effects.push(fn) }, useTransition: () => [false, fn => fn()],
  }
  const { load } = fixtureLoader(fixture('photo_print'), { react: mock, router: { refresh: () => refreshes++ } })
  const Wrapper = load('components/order/unified-order-workflow.tsx').UnifiedOrderWorkflow
  const render = (next = authority, revision = 'same-render') => {
    authority = next; cursor = 0; refCursor = 0; callbackCursor = 0; effects.length = 0
    const wrapper = Wrapper({ photo: authority, revision, children: null })
    const provider = wrapper.type(wrapper.props)
    effects.forEach(fn => fn())
    return provider.props.value
  }
  authority = { scope: 'branch-A:file-A', configuration: 'two', quotation: 'two' }
  let state = render(); state.photoChanged('two'); state = render(); assert.equal(state.current, true)
  state.invalidate(); state.photoChanged('three'); state = render(); assert.equal(state.current, false)
  const request = { selection: 'three' }; state.start(request); state = render(); assert.equal(state.frozen, true)
  state.saved(request); state.finish(request); state = render(); assert.equal(state.current, false)
  assert.equal(state.frozen, false, 'a lost refresh must leave editing/recovery usable')
  state = render({ scope: 'branch-A:file-A', configuration: 'two', quotation: 'two' }, 'unrelated-new-render')
  assert.equal(state.current, false, 'a random changed revision cannot admit stale pricing')
  state = render({ scope: 'branch-A:file-A', configuration: 'three', quotation: 'two' })
  assert.equal(state.current, false, 'fresh configuration with old quote remains nonpayable')
  state = render({ scope: 'branch-B:file-A', configuration: 'three', quotation: 'three' })
  assert.equal(state.current, false, 'branch/file scope cannot change under a submitted write')
  state = render({ scope: 'branch-A:file-A', configuration: 'three', quotation: 'three' })
  assert.equal(state.current, true, 'matching protected read reconciles without a changed UUID')
  state.invalidate(); state.photoChanged('four'); state = render()
  state = render({ scope: 'branch-A:file-A', configuration: 'three', quotation: 'three' }, 'late-old-result')
  assert.equal(state.current, false, 'late prior response cannot clear newer edits')
  state.saved(request); state.finish(request); state = render()
  assert.equal(state.current, false, 'late completion cannot revive an invalidated request')
  const four = { selection: 'four' }; state.start(four); state = render(); state.finish(four); state = render()
  assert.equal(state.current, false, 'failed save remains dirty'); assert.equal(state.frozen, false)
  state.start(four); state = render(); state.saved(four); state.finish(four); state = render()
  assert.equal(state.current, false)
  state = render({ scope: 'branch-A:file-A', configuration: 'four', quotation: 'four' })
  assert.equal(state.current, true)
  state.start(four); state = render(); state.saved(four); state.finish(four); state = render()
  assert.equal(state.current, false, 'successful no-op save still requires a post-save authoritative read')
  state = render({ ...authority }); assert.equal(state.current, true)
  assert.equal(refreshes, 0, 'this projection-only mock does not flush passive effects; refresh dispatch is deferred, not called inside saved()')
})

test('Photo foreground recovery distinguishes automatic invalidation from genuine unsaved preferences', () => {
  const oldWindow = globalThis.window, oldDocument = globalThis.document
  const slots = [], refs = [], effects = [], layouts = [], listeners = new Map()
  let cursor = 0, refCursor = 0, authority, mounted = false, reads = 0
  globalThis.window = { addEventListener: (name, fn) => listeners.set(name, fn), removeEventListener() {} }
  globalThis.document = { visibilityState: 'visible', addEventListener() {}, removeEventListener() {} }
  const mock = { ...React,
    useState(initial) { const i = cursor++; if (!(i in slots)) slots[i] = initial; return [slots[i], value => { slots[i] = typeof value === 'function' ? value(slots[i]) : value }] },
    useRef(initial) { const i = refCursor++; return refs[i] ?? (refs[i] = { current: initial }) },
    useCallback: fn => fn, useEffect: fn => effects.push(fn), useLayoutEffect: fn => layouts.push(fn),
  }
  const modules = { [resolve(root, 'lib/order/unified-refresh.ts')]: { createUnifiedRefreshFlight: () => ({ request: () => { reads++; return true }, committed() {}, dispose() {} }) } }
  const { load } = fixtureLoader(fixture('photo_print'), { react: mock, modules })
  const Wrapper = load('components/order/unified-order-workflow.tsx').UnifiedOrderWorkflow
  const render = () => {
    cursor = 0; refCursor = 0; effects.length = 0; layouts.length = 0
    const wrapper = Wrapper({ photo: authority, revision: 'same', children: null }), provider = wrapper.type(wrapper.props)
    layouts.forEach(fn => fn()); if (!mounted) { effects[0](); mounted = true } effects.at(-1)()
    return provider.props.value
  }
  try {
    authority = { scope: 'draft:branch:fileB', configuration: null, quotation: null }
    let value = render(); value.invalidate(false); value = render()
    assert.equal(value.reconcilePreferences, true, 'an initial automatic submit is not a customer edit')
    listeners.get('focus')(); value = render(); assert.equal(reads, 1)
    authority = { ...authority, configuration: 'three', quotation: 'three' }
    value = render(); value.photoChanged('three'); value = render(); assert.equal(value.current, true)
    value.invalidate(); value.photoChanged('unsaved-four'); value = render()
    assert.equal(value.reconcilePreferences, false); assert.equal(value.current, false)
    listeners.get('focus')(); assert.equal(reads, 1, 'focus cannot overwrite genuine unsaved choices')
    authority = { ...authority, configuration: 'server-five', quotation: 'server-five' }
    value = render(); assert.equal(value.reconcilePreferences, false); assert.equal(value.current, false)
    value.invalidate(false); value = render(); assert.equal(value.reconcilePreferences, false, 'automatic events cannot erase the customer edit marker')
  } finally { globalThis.window = oldWindow; globalThis.document = oldDocument }
})

test('Photo checking may pin a matching replacement after no-file, but never relaxes saved-mutation scope', () => {
  const oldWindow = globalThis.window, oldDocument = globalThis.document
  const scope = (file, draft = 'draft', branch = 'branch') => JSON.stringify([draft, branch, file])
  try {
    function setup() {
      const slots = [], refs = [], effects = [], layouts = [], listeners = new Map()
      let cursor = 0, refCursor = 0, mounted = false, authority = { scope: scope(null), configuration: null, quotation: null }
      globalThis.window = { addEventListener: (name, fn) => listeners.set(name, fn), removeEventListener() {} }
      globalThis.document = { visibilityState: 'visible', addEventListener() {}, removeEventListener() {} }
      const mock = { ...React,
        useState(initial) { const i = cursor++; if (!(i in slots)) slots[i] = initial; return [slots[i], value => { slots[i] = typeof value === 'function' ? value(slots[i]) : value }] },
        useRef(initial) { const i = refCursor++; return refs[i] ?? (refs[i] = { current: initial }) },
        useCallback: fn => fn, useEffect: fn => effects.push(fn), useLayoutEffect: fn => layouts.push(fn),
      }
      const modules = { [resolve(root, 'lib/order/unified-refresh.ts')]: { createUnifiedRefreshFlight: () => ({ request: () => true, committed() {}, dispose() {} }) } }
      const { load } = fixtureLoader(fixture('photo_print'), { react: mock, modules })
      const Wrapper = load('components/order/unified-order-workflow.tsx').UnifiedOrderWorkflow
      const render = next => {
        if (next) authority = next
        cursor = 0; refCursor = 0; effects.length = 0; layouts.length = 0
        const wrapper = Wrapper({ photo: authority, revision: 'unchanged', children: null }), provider = wrapper.type(wrapper.props)
        layouts.forEach(fn => fn()); if (!mounted) { effects[0](); mounted = true } effects.at(-1)()
        return provider.props.value
      }
      render(); listeners.get('focus')(); render()
      return { render, slots }
    }
    const replacement = { scope: scope('B'), configuration: 'B:three', quotation: 'B:three' }
    let f = setup(), value = f.render(); value.photoChanged('B:three')
    value = f.render(replacement)
    assert.equal(value.current, false, 'the render requesting a scope checkpoint cannot immediately authorize')
    assert.equal(f.slots[2].scope, scope('B'))
    value = f.render(); assert.equal(value.current, true, 'committed matching replacement recovers without another focus/reload')
    value.photoChanged('A:two'); value = f.render({ scope: scope('A'), configuration: 'A:two', quotation: 'A:two' })
    assert.equal(value.current, false, 'a late prior-file response cannot replace the pinned read identity')
    assert.equal(f.slots[2].scope, scope('B'))
    for (const bad of [
      { ...replacement, quotation: null }, { ...replacement, quotation: 'old' },
      { ...replacement, scope: scope('B', 'foreign') }, { ...replacement, scope: scope('B', 'draft', 'foreign') },
      { ...replacement, scope: 'malformed' },
    ]) {
      f = setup(); value = f.render(); value.photoChanged('B:three'); value = f.render(bad); value = f.render()
      assert.equal(value.current, false); assert.equal(f.slots[2].scope, scope(null))
    }
    f = setup(); value = f.render(); value.photoChanged('B:three'); f.slots[3] = 'pending'
    value = f.render(replacement); assert.equal(value.current, false); assert.equal(f.slots[2].scope, scope(null))
    f.slots[3] = 'idle'; value = f.render(); value = f.render(); assert.equal(value.current, true)
    f = setup(); value = f.render(); value.invalidate(); value.photoChanged('customer-four')
    value = f.render(replacement); value = f.render(); assert.equal(value.current, false); assert.equal(value.reconcilePreferences, false)
    assert.equal(f.slots[2].phase, 'dirty', 'a read cannot erase a newer customer edit')
    f = setup(); value = f.render(); value.photoChanged('B:three'); const write = { selection: 'B:three' }
    value.start(write); value = f.render(replacement); assert.equal(value.current, false); assert.equal(value.frozen, true)
    assert.equal(f.slots[2].scope, scope(null), 'a concurrent mutation retains its actual request scope')
    value.saved(write); value.finish(write); value = f.render({ ...replacement }); value = f.render()
    assert.equal(value.current, false); assert.equal(f.slots[2].phase, 'saved'); assert.equal(f.slots[2].scope, scope(null), 'saved mutations must never use read-only scope adoption')
  } finally { globalThis.window = oldWindow; globalThis.document = oldDocument }
})

test('Photo authority binds draft, branch, validated file and matching protected quotation without browser pricing', () => {
  const data = fixture('photo_print'), { load } = fixtureLoader(data)
  const { unifiedPhotoAuthority, unifiedPhotoSelectionKey } = load('lib/order/unified-order-state.ts')
  const projection = unifiedPhotoAuthority(data.quote.branch.id, data.configuration, data.quote)
  assert.equal(projection.configuration, projection.quotation)
  assert.equal(projection.configuration, unifiedPhotoSelectionKey({ submissionId: data.configuration.submission_id, fileId: data.file.id,
    mode: 'loose_print', optionCode: 'synthetic_photo', material: 'matte', quantity: 2, addOns: [], nameToDisplay: null }))
  for (const mutate of [q => { q.photo_configuration.sets_or_pieces = 3 }, q => { q.branch.id = id(90) }, q => { q.files[0].id = id(91) }, q => { q.is_locked = true }]) {
    const quote = structuredClone(data.quote); mutate(quote)
    assert.equal(unifiedPhotoAuthority(data.quote.branch.id, data.configuration, quote).quotation, null)
  }
  data.configuration.file.validation_status = 'pending'
  assert.equal(unifiedPhotoAuthority(data.quote.branch.id, data.configuration, data.quote).configuration, null)
})

test('artwork refresh leaves the write continuation, coalesces foreground intents, and waits for a commit', () => {
  const { load } = fixtureLoader(fixture('photo_print'))
  const { createUnifiedRefreshFlight } = load('lib/order/unified-refresh.ts')
  const timers = new Map(), phases = []
  let serial = 0, refreshes = 0, writing = true
  const oldSet = globalThis.setTimeout, oldClear = globalThis.clearTimeout
  globalThis.setTimeout = (callback, delay) => { timers.set(++serial, { callback, delay }); return serial }
  globalThis.clearTimeout = id => timers.delete(id)
  try {
    const gate = createUnifiedRefreshFlight(() => { assert.equal(writing, false); refreshes++ }, phase => phases.push(phase))
    const baseline = { quantity: 2 }
    assert.equal(gate.request(baseline), true)
    assert.equal(refreshes, 0, 'saved() cannot synchronously entangle a router action with its unfinished write')
    writing = false
    assert.equal(gate.request(baseline), false, 'focus/pageshow/visibility cannot supersede an active read')
    const [key, timer] = [...timers].find(([, t]) => t.delay === 0); timers.delete(key); timer.callback()
    assert.equal(refreshes, 1)
    gate.committed(baseline)
    assert.deepEqual(phases, ['pending'], 'a response without a new committed projection is insufficient')
    gate.committed({ quantity: 3 })
    assert.deepEqual(phases, ['pending', 'idle'])
    assert.equal(timers.size, 0)
    assert.equal(gate.request({ quantity: 3 }), true)
    gate.dispose(); assert.equal(timers.size, 0)
  } finally { globalThis.setTimeout = oldSet; globalThis.clearTimeout = oldClear }
})

test('a stalled artwork refresh reports recovery without retrying or authorizing data', () => {
  const { load } = fixtureLoader(fixture())
  const { createUnifiedRefreshFlight } = load('lib/order/unified-refresh.ts')
  const timers = new Map(), phases = []
  const oldSet = globalThis.setTimeout, oldClear = globalThis.clearTimeout
  let serial = 0, refreshes = 0
  globalThis.setTimeout = (callback, delay) => { timers.set(++serial, { callback, delay }); return serial }
  globalThis.clearTimeout = id => timers.delete(id)
  try {
    const gate = createUnifiedRefreshFlight(() => refreshes++, phase => phases.push(phase)), baseline = {}
    gate.request(baseline)
    for (const [id, t] of [...timers].sort((a, b) => a[1].delay - b[1].delay)) { timers.delete(id); t.callback() }
    assert.equal(refreshes, 1); assert.deepEqual(phases, ['pending', 'stalled'])
    assert.equal(gate.request(baseline), false, 'uncertain refresh must not cause an automatic retry loop')
    gate.committed(baseline); assert.equal(phases.at(-1), 'stalled')
    gate.dispose()
  } finally { globalThis.setTimeout = oldSet; globalThis.clearTimeout = oldClear }
})

test('Tarpaulin authority and latest selection bind all existing preferences, file and branch', () => {
  const data = fixture('tarpaulin_printing'), { load } = fixtureLoader(data)
  const { unifiedTarpaulinAuthority, unifiedTarpaulinSelectionKey } = load('lib/order/unified-order-state.ts')
  const authority = unifiedTarpaulinAuthority(data.quote.branch.id, data.configuration, data.quote, [data.file])
  assert.equal(authority.configuration, authority.quotation)
  assert.equal(authority.configuration, unifiedTarpaulinSelectionKey(data.configuration.submission_id, data.file.id, data.configuration.draft))
  for (const mutate of [q => { q.configuration.quantity = 3 }, q => { q.configuration.orientation = 'landscape' },
    q => { q.configuration.tarpaulin_size_id = id(92) }, q => { q.configuration.tarpaulin_material_id = id(93) },
    q => { q.configuration.eyelets = 'perimeter_eyelets' }, q => { q.configuration.hemming_units = 2 },
    q => { q.configuration.layout_design = true }, q => { q.branch.id = id(90) },
    q => { q.files[0].file_id = id(91) }, q => { q.is_locked = true }]) {
    const q = structuredClone(data.quote); mutate(q)
    const next = unifiedTarpaulinAuthority(data.quote.branch.id, data.configuration, q, [data.file])
    assert.notEqual(next.configuration, next.quotation)
  }
  assert.equal(unifiedTarpaulinAuthority(data.quote.branch.id, data.configuration, data.quote, [{ ...data.file, validation_status: 'pending' }]).quotation, null)
  assert.notEqual(authority.configuration, unifiedTarpaulinSelectionKey(data.configuration.submission_id, data.file.id, { ...data.configuration.draft, quantity: 3 }))
})

test('standalone Photo still saves once and navigates to its existing review; a blocked coordinator cannot write', async () => {
  for (const blocked of [false, true]) {
    let writes = 0
    const pushes = [], data = fixture('photo_print')
    const { load } = fixtureLoader(data, {
      reactFile: 'photo-print-setup.tsx',
      react: { ...React, useState: initial => [initial, () => {}], useRef: initial => ({ current: initial }), useEffect() {}, useTransition: () => [false, callback => callback()] },
      router: { push: path => pushes.push(path) },
      modules: {
        [resolve(root, 'components/order/unified-order-workflow.tsx')]: { useUnifiedOrder: () => blocked ? { start: () => false } : null },
        [resolve(root, 'app/order/draft/[submissionId]/photo-actions.ts')]: { savePhotoConfiguration: async () => { writes++; return { status: 'success', reviewPath: '/existing-photo-review' } } },
      },
    })
    const form = load('app/order/draft/[submissionId]/photo-print-setup.tsx').PhotoPrintSetup({ configuration: data.configuration, showPricing: false })
    form.props.onSubmit({ preventDefault() {} }); form.props.onSubmit({ preventDefault() {} })
    await new Promise(resolve => setImmediate(resolve))
    assert.equal(writes, blocked ? 0 : 1)
    assert.deepEqual(pushes, blocked ? [] : ['/existing-photo-review'])
  }
})

test('an artwork edit blocked by foreground refresh is submitted once when enabled; begun/failed writes are not retried', () => {
  const timers = new Map(), refs = [{ current: null }, { current: null }, { current: false }]
  const context = { frozen: true, deferWhileRefreshing: true, invalidate() {} }
  let serial = 0, cursor = 0, effects = [], submissions = 0
  const oldSet = globalThis.setTimeout, oldClear = globalThis.clearTimeout
  globalThis.setTimeout = callback => { timers.set(++serial, callback); return serial }
  globalThis.clearTimeout = id => timers.delete(id)
  try {
    const mock = { ...React, useContext: () => context, useCallback: fn => fn, useRef: value => { const i = cursor++; return refs[i] ?? (refs[i] = { current: value }) }, useEffect: fn => effects.push(fn), useLayoutEffect: fn => fn() }
    const { load } = fixtureLoader(fixture(), { react: mock })
    const Component = load('components/order/unified-order-workflow.tsx').UnifiedAutoConfiguration
    const render = () => { cursor = 0; effects = []; return Component({ children: null }) }
    let tree = render()
    refs[0].current = { disabled: true, querySelector: () => ({ checkValidity: () => true, requestSubmit: () => { tree.props.onSubmitCapture(); submissions++ } }) }
    effects[0](); tree.props.onChangeCapture()
    const fire = () => { const [id, fn] = timers.entries().next().value; timers.delete(id); fn() }
    fire(); assert.equal(submissions, 0); assert.equal(refs[2].current, true)
    context.frozen = false; refs[0].current.disabled = false
    tree = render(); effects.at(-1)(); assert.equal(timers.size, 1)
    fire(); assert.equal(submissions, 1); assert.equal(refs[2].current, false)
    context.frozen = true; tree = render(); effects.at(-1)()
    context.frozen = false; tree = render(); effects.at(-1)()
    assert.equal(timers.size, 0, 'a failed already-submitted write requires explicit retry')
    tree.props.onChangeCapture(); tree.props.onSubmitCapture()
    assert.equal(timers.size, 0, 'explicit form submission cancels its debounce intent')
    context.current = true; tree = render(); effects[0](); fire()
    assert.equal(submissions, 1, 'an already current quotation is not invalidated by the initial automatic submit')
    tree.props.onChangeCapture(); fire()
    assert.equal(submissions, 2, 'a genuine customer edit still writes even when the last protected read was current')
  } finally { globalThis.setTimeout = oldSet; globalThis.clearTimeout = oldClear }
})

test('inline Tarpaulin captures the accepted controls before disabling; standalone retains its form action', async () => {
  const NativeFormData = globalThis.FormData
  try {
    globalThis.FormData = class extends NativeFormData {
      constructor() { super(); this.set('quantity', '3'); this.set('eyelets', 'four_corner_eyelets') }
    }
    for (const mode of ['inline', 'blocked', 'rejected', 'standalone']) {
      const data = fixture('tarpaulin_printing'), calls = [], saved = [], finished = []
      let cursor = 0, request
      const context = mode === 'standalone' ? null : {
        start: value => { request = value; return mode === 'blocked' ? false : undefined },
        saved: value => saved.push(value), finish: value => finished.push(value),
      }
      const { load } = fixtureLoader(data, {
        reactFile: 'tarpaulin-configuration-form.tsx',
        react: { ...React, useState: initial => [cursor++ === 0 ? 3 : initial, () => {}], useRef: value => ({ current: value }), useEffect() {} },
        modules: {
          [resolve(root, 'components/order/unified-order-workflow.tsx')]: { useUnifiedOrder: () => context },
          [resolve(root, 'app/order/draft/[submissionId]/configuration/tarpaulin-actions.ts')]: {
            saveTarpaulinConfiguration: async (id, input) => { calls.push({ id, input }); return mode === 'rejected' ? { error: 'Rejected' } : { reviewPath: '/existing-review' } },
          },
        },
      })
      const form = load('app/order/draft/[submissionId]/configuration/tarpaulin-configuration-form.tsx').TarpaulinConfigurationForm({ catalog: data.configuration, fileId: data.file.id })
      if (mode === 'standalone') { assert.equal(typeof form.props.action, 'function'); assert.equal(form.props.onSubmit, undefined); continue }
      assert.equal(form.props.action, undefined)
      let prevented = false
      form.props.onSubmit({ preventDefault() { prevented = true }, currentTarget: {} })
      await new Promise(resolve => setImmediate(resolve))
      assert.equal(prevented, true)
      assert.equal(calls.length, mode === 'blocked' ? 0 : 1)
      if (calls.length) {
        assert.equal(calls[0].input.quantity, 3)
        assert.equal(JSON.parse(request.selection)[5], 3)
        assert.deepEqual(finished, [request])
        assert.deepEqual(saved, mode === 'rejected' ? [] : [request])
      }
    }
  } finally { globalThis.FormData = NativeFormData }
})

test('Guest Photo binds inline reconciliation to the accepted selection and preserves standalone review', async () => {
  for (const mode of ['inline', 'blocked', 'rejected', 'standalone']) {
    const data = fixture('photo_print'), saved = [], calls = [], pushes = [], feedback = []
    let cursor = 0, request
    const context = mode === 'standalone' ? null : {
      start: value => { request = value; return mode === 'blocked' ? false : undefined },
      saved: value => saved.push(value), finish() {},
    }
    const { load } = fixtureLoader(data, {
      reactFile: 'photo-print-form.tsx',
      react: { ...React, useState: initial => { const index = cursor++; return index === 6 ? ['Earlier validation error', value => feedback.push(value)] : [index === 3 ? 3 : initial, () => {}] }, useRef: value => ({ current: value }), useEffect() {}, useTransition: () => [false, callback => callback()] },
      router: { push: path => pushes.push(path) },
      modules: {
        [resolve(root, 'components/order/unified-order-workflow.tsx')]: { useUnifiedOrder: () => context },
        [resolve(root, 'app/guest/order/draft/[submissionId]/configuration/actions.ts')]: { saveGuestPhotoPrintConfiguration: async (id, input) => { calls.push({ id, input }); return mode === 'rejected' ? { status: 'error', message: 'Rejected' } : { status: 'success', reviewPath:`/guest/order/draft/${data.configuration.submission_id}/review` } } },
      },
    })
    const form = load('app/guest/order/draft/[submissionId]/configuration/photo-print-form.tsx').GuestPhotoPrintForm({ configuration: data.configuration, showPricing: false })
    form.props.onSubmit({ preventDefault() {} }); form.props.onSubmit({ preventDefault() {} })
    await new Promise(resolve => setImmediate(resolve))
    assert.equal(calls.length, mode === 'blocked' ? 0 : 1)
    if (calls.length) assert.equal(calls[0].input.quantity, 3)
    assert.deepEqual(saved, mode === 'inline' ? [request] : [])
    if(mode==='blocked')assert.deepEqual(feedback,[])
    else if(mode==='rejected')assert.equal(feedback.at(-1),'Rejected')
    else assert.equal(feedback.at(-1),'')
    assert.deepEqual(pushes, mode === 'standalone' ? [`/guest/order/draft/${data.configuration.submission_id}/review`] : [])
  }
})

test('CR-09 processing states use one compact indicator without notice boxes', () => {
  const { load } = fixtureLoader(fixture())
  const { OrderProcessingStatus } = load('components/order/order-processing-status.tsx')
  const dots = renderToStaticMarkup(React.createElement(OrderProcessingStatus, { label: 'Saving…' }))
  const analysis = renderToStaticMarkup(React.createElement(OrderProcessingStatus, { label: 'Analysis in progress…', indicator: 'spinner' }))
  assert.match(dots, /Saving/)
  assert.match(dots, /animate-pulse/)
  assert.doesNotMatch(dots, /border-blue-200 bg-blue-50|animate-spin/)
  assert.match(analysis, /animate-spin/)
  assert.doesNotMatch(analysis, /animate-pulse|Analysis in progress…/)
})

for (const actorCase of [
  { name: 'Registered', actor: { kind: 'registered', customerId: id(4) },
    originalRpc: 'prepare_registered_customer_draft_file_removal',
    analyzedRpc: 'prepare_registered_customer_analyzed_file_removal' },
  { name: 'Guest', actor: { kind: 'guest', sessionId: id(4), token: 'a'.repeat(64) },
    originalRpc: 'prepare_guest_draft_file_removal',
    analyzedRpc: 'prepare_guest_analyzed_file_removal' },
]) {
  for (const missingCode of ['PGRST202', '42883']) {
    test(`CR08 ${actorCase.name}: pre-migration missing analyzed RPC (${missingCode}) preserves protected removal`, async () => {
      const calls = []
      const { load } = fixtureLoader(fixture(), {
        rpc: name => {
          calls.push(name)
          if (name === actorCase.originalRpc) return { data: { status: 'protected' }, error: null }
          if (name === actorCase.analyzedRpc) return { data: null, error: { code: missingCode } }
          throw new Error('Unexpected removal RPC')
        },
        modules: {
          [resolve(root, 'lib/files/draft-write-safety.ts')]: { retainDraftFileForUnresolvedWrites: async () => false },
          [resolve(root, 'lib/files/draft-object-identity.ts')]: { matchesDraftObject: () => true },
        },
      })
      const { removeCustomerDraftFile } = load('lib/order/customer-draft-file-removal.ts')
      assert.equal(await removeCustomerDraftFile(actorCase.actor, id(1), id(2)), 'protected')
      assert.deepEqual(calls, [actorCase.originalRpc, actorCase.analyzedRpc])
    })
  }
  for (const [errorCode, expectedResult] of [['28000', 'unavailable'], ['42501', 'retryable']]) {
    test(`CR08 ${actorCase.name}: analyzed RPC ${errorCode} stays ${expectedResult}`, async () => {
      const { load } = fixtureLoader(fixture(), {
        rpc: name => name === actorCase.originalRpc
          ? { data: { status: 'protected' }, error: null }
          : name === actorCase.analyzedRpc
            ? { data: null, error: { code: errorCode } }
            : undefined,
        modules: {
          [resolve(root, 'lib/files/draft-write-safety.ts')]: { retainDraftFileForUnresolvedWrites: async () => false },
          [resolve(root, 'lib/files/draft-object-identity.ts')]: { matchesDraftObject: () => true },
        },
      })
      assert.equal(await load('lib/order/customer-draft-file-removal.ts')
        .removeCustomerDraftFile(actorCase.actor, id(1), id(2)), expectedResult)
    })
  }
}

for (const role of ['registered', 'guest']) {
  for (const [service, message] of [
    ['bw_print', 'SwiftPress B&W analysis is incomplete'],
    ['colored_print', 'SwiftPress Colored analysis is incomplete'],
    ['book_binding', 'SwiftPress Book Binding analysis is incomplete'],
  ]) test(`${role} ${service}: late incomplete analysis keeps uploader and payment safely blocked`, async () => {
    const data = fixture(service)
    const { html, calls } = await renderDraft(role, data, {
      rpc: name => (name.endsWith('_configuration') || name.endsWith('_preferences')) ? { data: null, error: { code: '55000', message } } : undefined,
    })
    assert.match(html, /Add files/)
    assert.match(html, /Refresh order/)
    assert.match(html, /Your order cost will appear here/)
    assert.doesNotMatch(html, /Synthetic authoritative line/)
    assert.ok(!calls.some(name => name.endsWith('_cost_preview')))
    assert.match(html, role === 'guest' ? /<fieldset disabled="">[\s\S]*Proceed to Payment/ : /disabled=""[^>]*>Proceed to Payment/)
  })
  test(`${role}: protected authorization failure is not treated as an analysis race`, async () => {
    await assert.rejects(renderDraft(role, fixture('bw_print'), {
      rpc: name => (name.endsWith('_configuration') || name.endsWith('_preferences')) ? { data: null, error: { code: '42501', message: 'permission denied' } } : undefined,
    }), /could not load/i)
  })
}


for (const role of ['registered', 'guest']) test(`${role}: stale page evidence preserves files and preferences while blocking the unverified quotation`, async () => {
 const data = fixture('bw_print')
 data.quote.page_cost_contract = { version: 1, pages: [], items: [] }
 const { html, calls } = await renderDraft(role, data)
 assert.match(html, /current quotation could not be verified/)
 assert.match(html, /files remain saved/)
 assert.match(html, /Refresh order/)
 assert.match(html, /Lecture_Notes.pdf/)
 assert.doesNotMatch(html, /Synthetic authoritative line/)
 assert.match(html, role === 'guest' ? /<fieldset disabled="">[\s\S]*Proceed to Payment/ : /disabled=""[^>]*>Proceed to Payment/)
 assert.ok(!calls.some(name => /^(set_|confirm_|calculate_|lock_)/.test(name)), 'rendering recovery performs no mutation')
})


for (const role of ['registered', 'guest']) test(`${role}: managed upload control starts disabled while saved-upload recovery is unresolved`, () => {
 const data = fixture('bw_print')
 const context = { ...data.context, files: [], maximum_file_size_bytes: 10485760 }
 const { load } = fixtureLoader(data, { modules: {
  [resolve(root, 'components/order/registered-draft-participation.tsx')]: { useRegisteredDraftLifecycle: () => true, useRegisteredDraftWriteTracking: () => true, useRegisteredDraftExclusiveWrites: () => true },
 } })
 const Upload = role === 'registered' ? load('app/order/draft/[submissionId]/registered-customer-file-upload.tsx').RegisteredCustomerFileUpload : load('app/guest/order/draft/[submissionId]/guest-file-upload.tsx').GuestFileUpload
 const html = renderToStaticMarkup(React.createElement(Upload, { context, unified: true, exclusiveUploads: true, serviceCode: 'bw_print', canProceedToAnalysis: false, photoReady: false, cancelAction: null, initialAnalysisState: 'idle' }))
 assert.match(html, /Checking for a saved upload/)
 assert.match(html, /<input[^>]*type="file"[^>]*disabled=""/)
 if (role === 'guest') { assert.match(html, /10 MB/); assert.doesNotMatch(html, /50 MB/) }
})


for (const role of ['registered', 'guest']) test(`${role}: quotation from another branch remains a hard denial`, async () => {
 const data = fixture(); data.quote.branch.id = id(99)
 await assert.rejects(renderDraft(role, data), /inconsistent quotation branch/)
})

for (const suffix of ['page.tsx', 'configuration/page.tsx', 'review/page.tsx']) {
 for (const code of ['57014', 'P0002']) test(`Guest ${suffix}: ${code} distinguishes unavailable dependency from absent draft`, async () => {
  const data = fixture()
  const { load } = fixtureLoader(data, { rpc: name => name === (suffix === 'page.tsx' ? 'get_guest_upload_context' : 'get_guest_submission') ? { data: null, error: { code } } : undefined })
  await assert.rejects(load(`app/guest/order/draft/[submissionId]/${suffix}`).default({ params: Promise.resolve({ submissionId: id(1) }) }), code === 'P0002' ? /NOT_FOUND/ : /could not load the Guest draft/)
 })
}


for (const service of ['bw_print', 'colored_print', 'book_binding']) {
  test(`${service}: a save preview must match the draft preferences and reconcile to the cent`, () => {
    const data = fixture(service)
    const { load } = fixtureLoader(data)
    const { documentCostDisplay } = load('lib/order/document-cost-display.ts')
    const display = documentCostDisplay(data.configuration, data.quote)
    assert.equal(display.total_amount, 24)
    assert.equal(display.cost_items[0].description, 'Synthetic authoritative line')
    assert.equal(display.files, JSON.stringify([id(2)]))
    assert.equal(display.branch, id(3))
    for (const change of [{ quantity: 4 }, { submission_id: id(9) }, { total_amount: 23.99 }]) {
      assert.equal(documentCostDisplay(data.configuration, { ...data.quote, ...change }), undefined)
    }
  })
}
