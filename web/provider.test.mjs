import test from 'node:test'
import assert from 'node:assert/strict'
import { providerTransport } from './edge/provider.mjs'
const origin = 'https://example.invalid'
test('retry only temporary identity GET failures, including a lost response body', async () => {
  for (const path of ['/auth/v1/user', '/auth/v1/.well-known/jwks.json']) {
    for (const status of [200, 401, 403, 429, 500, 502, 503, 504]) {
      let calls = 0
      const send = providerTransport(async () => {
        if (++calls > 1) return Response.json({ verified: true })
        if (status !== 200) return new Response(null, { status })
        return new Response(new ReadableStream({
          start(controller) { controller.error(new TypeError('lost body')) },
        }))
      }, origin)
      const response = await send(origin + path)
      if ([401, 403, 429].includes(status)) {
        assert.equal(response.status, status)
        assert.equal(calls, 1)
      } else {
        assert.deepEqual(await response.json(), { verified: true })
        assert.equal(calls, 2)
      }
    }
  }
})
test('identity verification recovers from a dropped connection and bounds a second stall', async () => {
  let attempts = 0
  const send = providerTransport(async (_, { signal }) => {
    if (++attempts === 1) throw new TypeError('connection reset')
    await new Promise(resolve => setTimeout(resolve, 20))
    signal.throwIfAborted()
  }, origin, null, 5)
  await assert.rejects(send(origin + '/auth/v1/user'), { name: 'TimeoutError' })
  assert.equal(attempts, 2)
})

test('a stalled identity read can reconnect once within the outer deadline', async () => {
  let calls = 0
  const fetch = providerTransport(
    async (_, opts) => {
      if (++calls === 2) return 'verified'
      await new Promise((resolve) => setTimeout(resolve, 15))
      opts.signal.throwIfAborted()
    },
    origin,
    null,
    5,
  )
  assert.equal(
    await fetch(origin + '/rest/v1/rpc/current_user_role', { method: 'POST', body: '{}' }),
    'verified',
  )
  assert.equal(calls, 2)
})
test('no replay of password exchange, state changes, or cancelled checks', async () => {
  for (const path of ['/auth/v1/token', '/rest/v1/rpc/submit_order', '/rest/v1/rpc/current_user_role']) {
    let calls = 0
    const send = providerTransport(
      async () => {
        calls++
        await new Promise((resolve) => setTimeout(resolve, 10))
        throw Error('offline')
      },
      origin,
      null,
      1,
    )
    await assert.rejects(
      send(origin + path, {
        method: 'POST',
        body: '{}',
        signal: path.endsWith('role') ? AbortSignal.abort() : undefined,
      }),
    )
    assert.equal(calls, 1)
  }
})

test('allowlisted role reads recover once from a transport error but never replay a denial', async () => {
  for (const status of [0, 403, 503]) {
    let calls = 0
    const send = providerTransport(async () => {
      if (++calls === 1 && !status) throw new TypeError('connection reset')
      return new Response(null, { status: calls === 1 ? status : 200 })
    }, origin)
    const result = await send(origin + '/rest/v1/rpc/current_user_role', { method: 'POST', body: '{}' })
    assert.equal(calls, status === 403 ? 1 : 2)
    assert.equal(result.status, status === 403 ? 403 : 200)
  }
})
