import assert from 'node:assert/strict'
import test from 'node:test'
import { resolve } from 'node:path'
import { fixture, fixtureLoader, id, root } from './unified-order-fixtures.mjs'

for (const service of ['bw_print','colored_print','book_binding']) {
  test(service + ' immediately displays only a matching verified analysis quote', async () => {
    const data = fixture(service)
    const calls = []
    const client = {
      auth: { getClaims: async () => ({ data: { claims: { sub: id(101) } } }) },
      rpc: async name => {
        calls.push(name)
        return { data: name === 'complete_customer_document_quote' ? data.quote : data.configuration }
      },
    }
    const { load } = fixtureLoader(data, { modules: {
      [resolve(root, 'lib/supabase/client.ts')]: { createClient: () => client },
    } })
    const { completeDocumentDisplay } = load('lib/order/complete-document-display.ts')
    const display = (owner = id(101), branch = id(3), file = id(2)) =>
      completeDocumentDisplay(owner, id(1), service, branch, JSON.stringify([file]))
    assert.equal(await display(id(102)), undefined)
    assert.equal(calls.length, 0)
    assert.equal((await display())?.verified, true)
    assert.deepEqual(calls, ['get_registered_customer_' + service + '_preferences', 'complete_customer_document_quote'])
    assert.equal(await display(id(101), id(4)), undefined)
    assert.equal(await display(id(101), id(3), id(8)), undefined)
    data.configuration.quantity++
    assert.equal(await display(), undefined)
    data.configuration.quantity--
    data.quote.is_locked = true
    assert.equal(await display(), undefined)
  })
}
