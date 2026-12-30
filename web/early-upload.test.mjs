import test from 'node:test'
import assert from 'node:assert/strict'
import { createEarlyUpload } from './early-upload.mjs'

const draft = { submission_id: 'id', branch_id: 'branch', service_code: 'bw_print',
  files: [], pending_removals: [], can_upload_more: true }

function start() {
  const store = createEarlyUpload()
  store.begin('user', 'branch', 'bw_print')
  const { token } = store.get()
  return { store, token }
}

test('staged file can be removed, replaced and delivered only once after verification', () => {
  const { store, token } = start()
  store.select(token, 'first')
  store.select(token, null)
  assert.equal(store.get().file, null)
  store.bind(token, '/order/draft/id')
  store.select(token, 'second')
  const files = []
  for (const ready of [false, true, true]) {
    store.receive('user', draft, ready, file => files.push(file))
    assert.deepEqual(files, ready ? ['second'] : [])
  }
})

test('picker can finish after route change but never after cancellation or replacement', () => {
  const { store, token } = start()
  store.bind(token, '/order/draft/id')
  store.opening(token)
  store.receive('user', draft, true, assert.fail)()
  store.select(token, 'late')
  store.clear()
  store.begin('user', 'branch', 'bw_print')
  assert.equal(store.bind(token, '/order/draft/id'), false)
  store.select(token, 'old')
  assert.equal(store.get().file, null)
  const next = store.get().token
  store.bind(next, '/order/draft/id')
  const files = []
  store.opening(next)
  store.receive('user', draft, true, file => files.push(file))
  store.select(next, 'new')
  assert.deepEqual(files, ['new'])
})

test('discard selection on identity, draft, branch, service or upload slot mismatch', () => {
  for (const change of [{ owner: 'other' }, { submission_id: 'other' }, { branch_id: 'other' },
    { service_code: 'photo_print' }, { files: [{}] }, { pending_removals: [{}] }, { can_upload_more: false }]) {
    const { store, token } = start()
    store.bind(token, '/order/draft/id')
    store.select(token, 'file')
    store.receive(change.owner || 'user', { ...draft, ...change }, true, assert.fail)
    assert.equal(store.get(), null)
  }
})
