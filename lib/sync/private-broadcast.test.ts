import assert from 'node:assert/strict'
import test from 'node:test'

import type { PrivateBroadcastClient, PrivateBroadcastScope, PrivateBroadcastSubscription as SubscriptionType } from './private-broadcast'
import type { RefreshController as ControllerType } from './refresh-controller'

const { PrivateBroadcastSubscription, authorizedPrivateTopics } = await import('./private-broadcast' + '.ts') as {
  PrivateBroadcastSubscription: typeof SubscriptionType
  authorizedPrivateTopics: (scope: PrivateBroadcastScope | null) => string[]
}
const { RefreshController } = await import('./refresh-controller' + '.ts') as {
  RefreshController: typeof ControllerType
}

const branchA = '00000000-0000-4000-8000-000000303010'
const branchB = '00000000-0000-4000-8000-000000304010'
const accountA = '7654b6ad-967d-40a5-bcbf-8d369d7fa45b'
const eventId = 'a8cf10d5-66e6-46e2-9813-4ecef915240e'
const messageId = 'cebd35fd-b189-480a-a41a-2737cef8ec0e'

function scope(overrides: Partial<PrivateBroadcastScope> = {}): PrivateBroadcastScope {
  return {
    accountId: accountA, authRole: 'authenticated', profileRole: 'branch_admin',
    profileActive: true, branchId: branchA, branchActive: true,
    topics: [`swiftpress:branch:${branchA}`], ...overrides,
  }
}

function invalidation(feature = 'inventory', id = eventId) {
  return { payload: { id: messageId, feature, event_id: id } }
}

class FakeChannel {
  broadcast: ((message: unknown) => void) | null = null
  statusCallback: ((status: 'SUBSCRIBED' | 'CHANNEL_ERROR' | 'TIMED_OUT' | 'CLOSED') => void) | null = null
  on(_type: string, _filter: unknown, callback: (message: unknown) => void) {
    this.broadcast = callback
    return this
  }
  subscribe(callback: NonNullable<FakeChannel['statusCallback']>) {
    this.statusCallback = callback
    return this
  }
  status(value: 'SUBSCRIBED' | 'CHANNEL_ERROR' | 'TIMED_OUT' | 'CLOSED') {
    this.statusCallback?.(value)
  }
  emit(message: unknown) { this.broadcast?.(message) }
}

function fakeClient(accountId = accountA) {
  const channels = new Map<string, FakeChannel>()
  const removed: FakeChannel[] = []
  let authChange: ((event: string, session: { user: { id: string } } | null) => void) | null = null
  let authUnsubscribed = false
  let sessionAccountId = accountId
  const authTokens: string[] = []
  const client = {
    realtime: {
      async setAuth(token: string) { authTokens.push(token) },
    },
    auth: {
      async getUser() { return { data: { user: { id: accountId } }, error: null } },
      async getSession() { return { data: { session: { user: { id: sessionAccountId }, access_token: 'test-token-' + sessionAccountId } }, error: null } },
      onAuthStateChange(callback: typeof authChange) {
        authChange = callback
        return { data: { subscription: { unsubscribe() { authUnsubscribed = true } } } }
      },
    },
    channel(topic: string, options: { config: { private: boolean } }) {
      assert.equal(options.config.private, true)
      const channel = new FakeChannel()
      channels.set(topic, channel)
      return channel
    },
    async removeChannel(channel: FakeChannel) { removed.push(channel) },
  }
  return {
    client: client as unknown as PrivateBroadcastClient, channels, removed,
    authEvent(event: string, id: string | null) { authChange?.(event, id ? { user: { id } } : null) },
    setSessionAccountId(id: string) { sessionAccountId = id },
    get authTokens() { return authTokens },
    get authUnsubscribed() { return authUnsubscribed },
  }
}

function subscription(client: PrivateBroadcastClient, currentScope = scope(), handlers?: {
  refresh?: () => Promise<void>
  error?: () => void
  status?: (status: string) => void
  lost?: () => void
}) {
  return new PrivateBroadcastSubscription({
    client, scope: currentScope, topics: authorizedPrivateTopics(currentScope),
    requestRefresh: handlers?.refresh ?? (async () => {}),
    onError: handlers?.error ?? (() => {}),
    onStatus: handlers?.status ?? (() => {}),
    onScopeLost: handlers?.lost ?? (() => {}),
  })
}

test('scope preflight rejects inactive, foreign, global and malformed topics', () => {
  assert.deepEqual(authorizedPrivateTopics(scope({ profileActive: false })), [])
  assert.deepEqual(authorizedPrivateTopics(scope({ branchActive: false })), [])
  assert.deepEqual(authorizedPrivateTopics(scope({ topics: [`swiftpress:branch:${branchB}`] })), [])
  assert.deepEqual(authorizedPrivateTopics(scope({ topics: ['swiftpress:super'] })), [])
  assert.deepEqual(authorizedPrivateTopics(scope({ topics: ['swiftpress:unknown'] })), [])
  assert.deepEqual(authorizedPrivateTopics(scope({ topics: ['swiftpress:configuration', 'swiftpress:configuration'] })), ['swiftpress:configuration'])
})

test('notification topics are restricted to the authenticated customer or staff profile', () => {
  assert.deepEqual(authorizedPrivateTopics(scope({ profileRole: 'customer', branchId: null, branchActive: false,
    topics: [`swiftpress:notification:customer:${accountA}`] })), [`swiftpress:notification:customer:${accountA}`])
  assert.deepEqual(authorizedPrivateTopics(scope({ profileRole: 'customer', branchId: null, branchActive: false,
    topics: [`swiftpress:notification:customer:${branchB}`] })), [])
  assert.deepEqual(authorizedPrivateTopics(scope({ topics: [`swiftpress:notification:staff:${accountA}`] })),
    [`swiftpress:notification:staff:${accountA}`])
  assert.deepEqual(authorizedPrivateTopics(scope({ topics: [`swiftpress:notification:staff:${branchB}`] })), [])
})

test('notification channels accept only content-free notification invalidations', async () => {
  const fake = fakeClient()
  let refreshes = 0
  const current = scope({ topics: [`swiftpress:notification:staff:${accountA}`] })
  const manager = subscription(fake.client, current, { refresh: async () => { refreshes += 1 } })
  await manager.start()
  const channel = fake.channels.get(`swiftpress:notification:staff:${accountA}`)!
  channel.status('SUBSCRIBED')
  channel.emit(invalidation('notifications'))
  channel.emit(invalidation('notifications'))
  channel.emit({ payload: { ...invalidation('notifications').payload, title: 'sensitive' } })
  channel.emit(invalidation('orders', 'f5019132-6fae-403a-b9b2-701ff54a2b0c'))
  assert.equal(refreshes, 1)
  manager.dispose()
})

test('invalid scope and Auth failure never create a channel', async () => {
  const invalid = fakeClient()
  let failures = 0
  await subscription(invalid.client, scope({ branchActive: false }), {
    error: () => { failures += 1 },
  }).start()
  assert.equal(invalid.channels.size, 0)
  assert.equal(failures, 1)

  const unavailable = fakeClient()
  unavailable.client.auth.getUser = (async () => { throw new Error('Auth unavailable') }) as typeof unavailable.client.auth.getUser
  await subscription(unavailable.client, scope(), {
    error: () => { failures += 1 },
  }).start()
  assert.equal(unavailable.channels.size, 0)
  assert.equal(failures, 2)
})

test('synchronous channel setup failure reports unavailable and cleans up', async () => {
  const fake = fakeClient()
  fake.client.channel = (() => { throw new Error('transport unavailable') }) as typeof fake.client.channel
  const statuses: string[] = []
  let errors = 0
  await subscription(fake.client, scope(), {
    status: (status) => { statuses.push(status) }, error: () => { errors += 1 },
  }).start()
  assert.deepEqual(statuses, ['unavailable'])
  assert.equal(errors, 1)
  assert.equal(fake.authUnsubscribed, true)
})

test('identity is checked before joining; disposed pending verification cannot join', async () => {
  const wrong = fakeClient(branchB)
  let lost = 0
  await subscription(wrong.client, scope(), { lost: () => { lost += 1 } }).start()
  assert.equal(wrong.channels.size, 0)
  assert.equal(lost, 1)

  const pending = fakeClient()
  let resolve!: (value: { data: { user: { id: string } }; error: null }) => void
  const client = pending.client as PrivateBroadcastClient
  const pendingUser = new Promise<{ data: { user: { id: string } }; error: null }>((done) => { resolve = done })
  client.auth.getUser = (() => pendingUser) as typeof client.auth.getUser
  const manager = subscription(client)
  const starting = manager.start()
  manager.dispose()
  resolve({ data: { user: { id: accountA } }, error: null })
  await starting
  assert.equal(pending.channels.size, 0)
  assert.equal(pending.authUnsubscribed, true)
})

test('initial join does not refresh; valid invalidations refresh once and duplicates or malformed payloads do nothing', async () => {
  const fake = fakeClient()
  let refreshes = 0
  const manager = subscription(fake.client, scope(), { refresh: async () => { refreshes += 1 } })
  await manager.start()
  const channel = fake.channels.get(`swiftpress:branch:${branchA}`)!
  channel.emit(invalidation())
  assert.equal(refreshes, 0)
  channel.status('SUBSCRIBED')
  assert.equal(refreshes, 0)
  channel.emit(invalidation())
  channel.emit(invalidation())
  channel.emit({ payload: { ...invalidation().payload, stock: 100 } })
  channel.emit(invalidation('configuration', 'f5019132-6fae-403a-b9b2-701ff54a2b0c'))
  assert.equal(refreshes, 1)
  manager.dispose()
  channel.emit(invalidation('inventory', 'f5019132-6fae-403a-b9b2-701ff54a2b0c'))
  assert.equal(refreshes, 1)
  assert.equal(fake.removed.length, 1)
})

test('failed join and reconnect request one catch-up read after all channels are ready', async () => {
  const fake = fakeClient()
  let refreshes = 0
  let errors = 0
  const statuses: string[] = []
  const current = scope({ profileRole: 'super_admin', topics: ['swiftpress:super', `swiftpress:branch:${branchA}`] })
  const manager = subscription(fake.client, current, {
    refresh: async () => { refreshes += 1 }, error: () => { errors += 1 },
    status: (status) => { statuses.push(status) },
  })
  await manager.start()
  const superChannel = fake.channels.get('swiftpress:super')!
  const branchChannel = fake.channels.get(`swiftpress:branch:${branchA}`)!
  superChannel.status('SUBSCRIBED')
  branchChannel.status('TIMED_OUT')
  assert.equal(errors, 1)
  branchChannel.status('SUBSCRIBED')
  await Promise.resolve()
  assert.equal(refreshes, 1)
  superChannel.status('CHANNEL_ERROR')
  superChannel.status('SUBSCRIBED')
  await Promise.resolve()
  assert.equal(refreshes, 2)
  superChannel.status('SUBSCRIBED')
  await Promise.resolve()
  assert.equal(refreshes, 2)
  assert.deepEqual(statuses, ['unavailable', 'ready', 'unavailable', 'ready'])
  manager.dispose()
})

test('shared event IDs across authorized topics are suppressed and bursts use RefreshController coalescing', async () => {
  const fake = fakeClient()
  let release!: () => void
  let calls = 0
  const first = new Promise<void>((resolve) => { release = resolve })
  const controller = new RefreshController(async () => {
    calls += 1
    if (calls === 1) await first
  }, (error) => { throw error })
  const current = scope({ profileRole: 'super_admin', topics: ['swiftpress:super', `swiftpress:branch:${branchA}`] })
  const manager = subscription(fake.client, current, { refresh: () => controller.request() })
  await manager.start()
  const superChannel = fake.channels.get('swiftpress:super')!
  const branchChannel = fake.channels.get(`swiftpress:branch:${branchA}`)!
  superChannel.status('SUBSCRIBED')
  branchChannel.status('SUBSCRIBED')
  superChannel.emit(invalidation())
  branchChannel.emit(invalidation())
  superChannel.emit(invalidation('transfer', 'f5019132-6fae-403a-b9b2-701ff54a2b0c'))
  assert.equal(calls, 1)
  release()
  await controller.request()
  assert.equal(calls, 2)
  manager.dispose()
  controller.dispose()
})

test('logout and account switch remove channels and ignore pending events', async () => {
  const fake = fakeClient()
  let lost = 0
  let refreshes = 0
  const manager = subscription(fake.client, scope(), {
    lost: () => { lost += 1 }, refresh: async () => { refreshes += 1 },
  })
  await manager.start()
  const channel = fake.channels.get(`swiftpress:branch:${branchA}`)!
  channel.status('SUBSCRIBED')
  fake.authEvent('SIGNED_IN', branchB)
  channel.emit(invalidation())
  assert.equal(lost, 1)
  assert.equal(refreshes, 0)
  assert.equal(fake.removed.length, 1)
  assert.equal(fake.authUnsubscribed, true)
  manager.dispose()
})

test('Super Admin order hints refresh once and reject unrelated payload features', async () => {
  const fake = fakeClient()
  let refreshes = 0
  const manager = subscription(fake.client, scope({ profileRole: 'super_admin', branchId: null,
    branchActive: false, topics: ['swiftpress:super'] }), { refresh: async () => { refreshes++ } })
  await manager.start()
  const channel = fake.channels.get('swiftpress:super')!
  channel.status('SUBSCRIBED')
  channel.emit(invalidation('orders'))
  channel.emit(invalidation('orders'))
  channel.emit(invalidation('notifications', 'f5019132-6fae-403a-b9b2-701ff54a2b0c'))
  assert.equal(refreshes, 1)
  manager.dispose()
})

test('private channels receive the current account token before join', async () => {
  const fake = fakeClient()
  const manager = subscription(fake.client)
  await manager.start()
  assert.deepEqual(fake.authTokens, ['test-token-' + accountA])
  assert.equal(fake.channels.size, 1)
  manager.dispose()
})

test('switched browser session cannot join channels using stale server scope', async () => {
  const fake = fakeClient()
  fake.setSessionAccountId(branchB)
  let lost = 0
  const manager = subscription(fake.client, scope(), { lost: () => { lost += 1 } })
  await manager.start()
  assert.equal(lost, 1)
  assert.equal(fake.channels.size, 0)
  assert.deepEqual(fake.authTokens, [])
  manager.dispose()
})

test('repeated denied joins are bounded and do not retry forever', async () => {
  const fake = fakeClient()
  let errors = 0
  const manager = subscription(fake.client, scope(), { error: () => { errors += 1 } })
  await manager.start()
  const channel = fake.channels.get(`swiftpress:branch:${branchA}`)!
  for (let i = 0; i < 25; i++) channel.status('CHANNEL_ERROR')
  assert.equal(errors, 5)
  assert.equal(fake.removed.length, 1)
  assert.equal(fake.authUnsubscribed, true)
  manager.dispose()
})
