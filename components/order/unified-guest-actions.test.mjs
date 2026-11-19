import assert from 'node:assert/strict'
import test from 'node:test'
import { resolve } from 'node:path'
import { fixture, fixtureLoader, id, root } from './unified-order-fixtures.mjs'

const actionPath = 'app/guest/order/draft/[submissionId]/configuration/actions.ts'
const previous = { status: 'idle', message: '' }
const services = [['BwPrint', 'bw_print'], ['ColoredPrint', 'colored_print'], ['BookBinding', 'book_binding']]
function form(overrides = {}) {
  const data = new FormData()
  for (const [key, value] of Object.entries({ paper_size: 'a4', paper_stock: '', quantity: '2', finishing_code: 'none', book_title_line_count: '1', book_name_count: '1', ...overrides })) data.set(key, value)
  return data
}
function harness(service, scenario = {}) {
  const data = fixture(service), calls = []
  const loader = fixtureLoader(data, { modules: {
    [resolve(root, 'lib/auth/guest-session.ts')]: { readGuestCredentials: async () => scenario.noSession ? null : { sessionId: id(4), token: 'synthetic-only' } },
    [resolve(root, 'lib/supabase/admin.ts')]: { createAdminClient: () => ({ rpc: async (name, args) => {
      calls.push({ name, args })
      const stage = name.startsWith('set_') ? 'save' : 'cost'
      return scenario[stage] ?? { data: stage === 'save' ? data.configuration : data.quote, error: null }
    } }) },
  } })
  return { actions: loader.load(actionPath), calls }
}
for (const [name, service] of services) {
  test(`Guest ${service}: inline and legacy share exact protected RPC arguments; only legacy redirects`, async () => {
    const inline = harness(service), legacy = harness(service)
    // Browser-supplied price/branch/session fields cannot replace trusted RPC arguments.
    const input = form({ total_amount: '0', branch_id: id(99), p_access_token: 'untrusted' })
    assert.deepEqual(await inline.actions[`saveGuest${name}ConfigurationInline`](id(1), input), { status: 'accepted', message: '' })
    await assert.rejects(legacy.actions[`saveGuest${name}Configuration`](id(1), previous, input), new RegExp(`REDIRECT:/guest/order/draft/${id(1)}/review`))
    assert.deepEqual(inline.calls, legacy.calls)
    assert.deepEqual(inline.calls.map(call => call.name), [`set_guest_${service}_configuration`, `calculate_guest_${service}_cost`])
    assert.equal(inline.calls[0].args.p_access_token, 'synthetic-only')
    for (const call of inline.calls) { assert.equal(call.args.p_submission_id, id(1)); assert.equal(call.args.p_session_id, id(4)); assert.ok(!('branch_id' in call.args)); assert.ok(!('total_amount' in call.args)) }
  })
  for (const [label, scenario] of Object.entries({ missingSession: { noSession: true }, expired: { save: { data: null, error: { code: '28000' } } }, expiredCost: { cost: { data: null, error: { code: '28000' } } }, rejected: { save: { data: null, error: { code: 'PT409' } } }, failedCost: { cost: { data: null, error: { code: 'XX000' } } } })) {
    test(`Guest ${service}: ${label} preserves legacy validation and error mapping`, async () => {
      const inline = harness(service, scenario), legacy = harness(service, scenario)
      const result = await inline.actions[`saveGuest${name}ConfigurationInline`](id(1), form())
      if (['missingSession', 'expired'].includes(label) || (label === 'expiredCost' && service !== 'book_binding')) {
        assert.equal(result.status, 'session-ended')
        await assert.rejects(legacy.actions[`saveGuest${name}Configuration`](id(1), previous, form()), /REDIRECT:\/guest\/session-ended/)
      } else {
        assert.equal(result.status, 'error')
        assert.deepEqual(await legacy.actions[`saveGuest${name}Configuration`](id(1), previous, form()), result)
      }
      assert.deepEqual(inline.calls, legacy.calls)
      if (label === 'missingSession') assert.equal(inline.calls.length, 0)
      if (['expired', 'rejected'].includes(label)) assert.equal(inline.calls.length, 1)
    })
  }
  test(`Guest ${service}: invalid identity, copies and service preferences fail before RPC`, async () => {
    for (const [submission, input] of [[id(1), form({ quantity: '0' })], ['invalid', form()], [id(1), form({ paper_size: 'invented' })], [id(1), form({ quantity: '2147483648' })]]) {
      const inline = harness(service), legacy = harness(service)
      const result = await inline.actions[`saveGuest${name}ConfigurationInline`](submission, input)
      assert.equal(result.status, 'error')
      assert.deepEqual(await legacy.actions[`saveGuest${name}Configuration`](submission, previous, input), result)
      assert.equal(inline.calls.length, 0); assert.equal(legacy.calls.length, 0)
    }
  })
}
for (const [name, service] of services.slice(0, 2)) {
  test(`Guest ${service}: malformed present projections fail closed and physical Folder is rejected`, async () => {
    for (const scenario of [{ save: { data: {}, error: null } }, { cost: { data: {}, error: null } }]) {
      const inline = harness(service, scenario), legacy = harness(service, scenario)
      const result = await inline.actions[`saveGuest${name}ConfigurationInline`](id(1), form())
      assert.equal(result.status, 'error')
      assert.deepEqual(await legacy.actions[`saveGuest${name}Configuration`](id(1), previous, form()), result)
      assert.deepEqual(inline.calls, legacy.calls)
    }
    for (const input of [form({ finishing_capability: 'physical', finishing_code: 'folder', folder_quantity: '1' }), form({ finishing_code: 'lamination', [`lamination_quantity:${id(2)}:1`]: '3' })]) {
      const inline = harness(service)
      assert.equal((await inline.actions[`saveGuest${name}ConfigurationInline`](id(1), input)).status, 'error')
      assert.equal(inline.calls.length, 0)
    }
  })
}

for (const [name, service] of services) {
  test(`Guest ${service}: form action refreshes only accepted server state and retains legacy navigation`, async () => {
    const React = await import('react')
    const file = { BwPrint: 'bw-print-form.tsx', ColoredPrint: 'colored-print-form.tsx', BookBinding: 'book-binding-form.tsx' }[name]
    for (const status of ['accepted', 'error', 'session-ended', 'legacy']) {
      const events = [], data = fixture(service)
      let submit
      const result = status === 'error' ? { status, message: 'Protected rejection' } : { status, message: '' }
      const workflow = status === 'legacy' ? null : { preferences: {}, start: () => events.push('start'), saved: () => events.push('refresh-authoritative'), finish: () => events.push('finish') }
      const actions = {
        [`saveGuest${name}ConfigurationInline`]: async () => { events.push('inline'); return result },
        [`saveGuest${name}Configuration`]: async () => { events.push('legacy'); return previous },
      }
      const loader = fixtureLoader(data, {
        reactFile: file,
        react: { ...React, useState: initial => [typeof initial === 'function' ? initial() : initial, () => {}], useActionState: (action, initial) => { submit = action; return [initial, () => {}, false] } },
        router: { replace: path => events.push(path) },
        modules: {
          [resolve(root, actionPath)]: actions,
          [resolve(root, 'components/order/unified-order-workflow.tsx')]: { useUnifiedOrder: () => workflow },
        },
      })
      loader.load(`app/guest/order/draft/[submissionId]/configuration/${file}`)[`Guest${name}Form`]({ configuration: data.configuration, blankPageKeys: [], printablePageKeys: [] })
      const returned = await submit(previous, form())
      if (status === 'accepted') { assert.deepEqual(events, ['start', 'inline', 'refresh-authoritative', 'finish']); assert.deepEqual(returned, previous) }
      if (status === 'error') { assert.deepEqual(events, ['start', 'inline', 'finish']); assert.deepEqual(returned, result) }
      if (status === 'session-ended') assert.deepEqual(events, ['start', 'inline', '/guest/session-ended', 'finish'])
      if (status === 'legacy') assert.deepEqual(events, ['legacy'])
    }
  })
}
