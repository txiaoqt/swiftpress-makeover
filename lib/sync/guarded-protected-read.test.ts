import assert from 'node:assert/strict'
import test from 'node:test'

import type { publishProtectedRead as GuardType } from './guarded-protected-read'

const { publishProtectedRead } = await import('./guarded-protected-read' + '.ts') as {
  publishProtectedRead: typeof GuardType
}

test('publishes a completed protected read in its active scope', async () => {
  const values: number[] = []
  await publishProtectedRead(new AbortController().signal, async () => 500,
    value => { values.push(value) })
  assert.deepEqual(values, [500])
})

test('account, branch, or route disposal discards a delayed response', async () => {
  const abort = new AbortController()
  let resolve!: (value: number) => void
  const pending = new Promise<number>(done => { resolve = done })
  const values: number[] = []
  const work = publishProtectedRead(abort.signal, () => pending, value => { values.push(value) })
  abort.abort()
  resolve(500)
  await work
  assert.deepEqual(values, [])
  let reads = 0
  await publishProtectedRead(abort.signal, async () => { reads += 1; return 1 }, () => {})
  assert.equal(reads, 0)
})

test('protected read failures propagate without publishing stale data', async () => {
  const values: number[] = []
  await assert.rejects(() => publishProtectedRead(new AbortController().signal,
    async () => { throw new Error('protected read denied') }, value => { values.push(value as number) }),
  /protected read denied/)
  assert.deepEqual(values, [])
})
