import assert from 'node:assert/strict'
import test from 'node:test'
import { openOrderSessionWithContentionRecovery } from './open-order-session.ts'

for (const code of ['55P03', '57014']) {
  test(`session retries one rolled-back ${code} and preserves its result`, async () => {
    let calls = 0
    const result = await openOrderSessionWithContentionRecovery(async () =>
      ++calls === 1 ? { error: { code }, data: null } : { error: null, data: 'active' })
    assert.equal(result.data, 'active')
    assert.equal(calls, 2)
  })
  test(`session contention ${code} has a strict retry bound`, async () => {
    let calls = 0
    const result = await openOrderSessionWithContentionRecovery(async () => {
      calls++
      return { error: { code }, data: null }
    })
    assert.equal(result.error.code, code)
    assert.equal(calls, 2)
  })
}
for (const code of ['PGRST202', '42883', '42501', 'PT409', 'P0002', 'UNKNOWN']) {
  test(`session does not retry ${code} or change fallback classification`, async () => {
    let calls = 0
    const result = await openOrderSessionWithContentionRecovery(async () => {
      calls++
      return { error: { code }, data: null }
    })
    assert.equal(result.error.code, code)
    assert.equal(calls, 1)
  })
}
test('session never retries transport failures or lost acknowledgments', async () => {
  let calls = 0
  await assert.rejects(openOrderSessionWithContentionRecovery(async () => {
    calls++
    throw Error('lost response')
  }), /lost response/)
  assert.equal(calls, 1)
})
