import assert from 'node:assert/strict'
import test from 'node:test'
import { draftTransport } from './draft-region.mjs'

const project = 'https://xmnjzalsoamrqsliybqr.supabase.co'
const path = '/order/new'
const init = { method: 'POST', headers: { 'X-SwiftPress': '1', 'X-Start-Order': 'bw_print' } }
const read = { method: 'POST', headers: { 'X-Session-Context': '1' } }

test('region hint is limited to this project and the two setup requests', async () => {
  const inspect = async (_, options) => ({ status: 200, headers: options.headers })
  const send = draftTransport(project, inspect)
  for (const [url, request] of [[path, init], ['/', read]]) {
    assert.deepEqual((await send(url, request, path)).headers, { ...request.headers, 'x-region': 'eu-west-1' })
    assert.equal((await send(url, request, '/dashboard')).headers, request.headers)
    assert.equal((await draftTransport('other', inspect)(url, request, path)).headers, request.headers)
  }
  const other = { headers: { 'X-Action': 'save' } }
  assert.equal((await send(path, other, path)).headers, other.headers)
})

for (const failure of ['error', 'offline']) {
  test(failure + ' never replays draft creation, next explicit attempt uses automatic routing', async () => {
    const calls = []
    const send = draftTransport(project, async (_, options) => {
      calls.push(options.headers['x-region'])
      if (failure === 'offline') throw new Error('lost response')
      return { status: 503 }
    })
    const attempt = () => send(path, init, path).catch(error => error.message)
    await attempt()
    assert.deepEqual(calls, ['eu-west-1'])
    await attempt()
    assert.deepEqual(calls, ['eu-west-1', undefined])
  })
}

test('cookie reads can recover from an unavailable region but cancellation stops them', async () => {
  const calls = []
  const send = draftTransport(project, async (_, opts) => {
    calls.push(opts.headers['x-region'])
    return { status: calls.length === 1 ? 502 : 200 }
  })
  assert.equal((await send('/', read, path)).status, 200)
  assert.deepEqual(calls, ['eu-west-1', undefined])
  let count = 0
  const abort = draftTransport(project, async () => { count++; throw Error('cancelled') })
  await assert.rejects(abort('/', { ...read, signal: AbortSignal.abort() }, path), /cancelled/)
  assert.equal(count, 1)
})

test('draft reads and pending edits use the nearby worker without replaying writes', async () => {
  const draft = '/order/draft/12345678-1234-1234-1234-123456789abc'
  const calls = []
  const send = draftTransport(project, async (_, opts) => {
    calls.push(opts.headers['x-region'])
    return { status: opts.headers['X-Action'] ? 503 : 200 }
  })
  await send(draft, { headers: {} }, draft)
  await send(draft, { headers: { 'X-Action': 'savePendingDocumentPreferences' } }, draft)
  assert.deepEqual(calls, ['eu-west-1', 'eu-west-1'])
  await send(draft, { headers: {} }, draft)
  assert.equal(calls[2], undefined)
})
