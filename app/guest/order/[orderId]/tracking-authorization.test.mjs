import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const orderId = '00000000-0000-4000-8000-000000000101'
const otherOrder = '00000000-0000-4000-8000-000000000102'
const credentials = { sessionId: '00000000-0000-4000-8000-000000000201', token: 'a'.repeat(64) }
const payload = { order_id: orderId, order_reference: 'SYNTHETIC', service_display_name: 'B&W Print',
  branch: { name: 'Synthetic branch', address: 'Synthetic address' }, status: 'confirmed', quantity: 1, total_amount: 10, history: [] }
function action({ access = credentials, error = null, data = payload } = {}) {
  const calls = []
  let credentialReads = 0
  const loaded = { exports: {} }
  const code = ts.transpileModule(readFileSync(new URL('./actions.ts', import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText
  new Function('exports', 'module', 'require', code)(loaded.exports, loaded, name => {
    if (name === 'next/navigation') return { redirect: path => { throw new Error(`redirect:${path}`) } }
    if (name.includes('auth/guest-session')) return { readGuestCredentials: async () => { credentialReads++; return access } }
    if (name.includes('supabase/admin')) return { createAdminClient: () => ({ rpc: async (name, args) => {
      calls.push({ name, args }); return { data, error }
    } }) }
    return require(name)
  })
  return { read: loaded.exports.readGuestOrderTracking, calls, credentialReads: () => credentialReads }
}

test('own-order refresh uses only server-held credentials and the protected tracking RPC', async () => {
  const context = action()
  const value = await context.read(orderId)
  assert.equal(value.orderId, orderId)
  assert.deepEqual(context.calls, [{ name: 'get_guest_order_tracking', args: {
    p_session_id: credentials.sessionId, p_access_token: credentials.token, p_order_id: orderId,
  } }])
  assert.equal(context.calls.length, 1)
})
for (const scenario of ['expired session', 'revoked session', 'incorrect credential']) {
  test(`${scenario} follows the authoritative session-ended result`, async () => {
    const context = action({ error: { code: '28000' }, data: null })
    await assert.rejects(context.read(orderId), /redirect:\/guest\/session-ended/)
    assert.equal(context.calls.length, 1)
  })
}
test('missing cookie credentials fail before a privileged database read', async () => {
  const context = action({ access: null })
  await assert.rejects(context.read(orderId), /redirect:\/guest\/session-ended/)
  assert.equal(context.calls.length, 0)
})
test('another Guest or an order/session mismatch cannot obtain an unauthorized projection', async () => {
  const context = action({ error: { code: 'P0002' }, data: null })
  assert.equal(await context.read(orderId), null)
  assert.equal(context.calls.length, 1)
})
test('a present but wrong-order RPC projection fails closed', async () => {
  const context = action({ data: { ...payload, order_id: otherOrder } })
  assert.equal(await context.read(orderId), null)
})
test('invalid route identity performs no credential or database read', async () => {
  const context = action()
  assert.equal(await context.read('not-an-order'), null)
  assert.equal(context.credentialReads(), 0)
  assert.equal(context.calls.length, 0)
})
test('tracking projection does not return injected session or claim secrets', async () => {
  const context = action({ data: { ...payload, session_id: credentials.sessionId,
    access_token: credentials.token, claim_token: '12345678', service_role_key: 'synthetic-server-secret' } })
  const value = JSON.stringify(await context.read(orderId))
  for (const secret of [credentials.sessionId, credentials.token, '12345678', 'synthetic-server-secret']) assert.equal(value.includes(secret), false)
})
