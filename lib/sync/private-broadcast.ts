import type { SupabaseClient } from '@supabase/supabase-js'

export type PrivateBroadcastClient = Pick<SupabaseClient, 'auth' | 'realtime' | 'channel' | 'removeChannel'>
export type PrivateBroadcastRole = 'customer' | 'branch_admin' | 'super_admin'
export type PrivateBroadcastFeature = 'inventory' | 'transfer' | 'orders' | 'configuration' | 'notifications'
export type PrivateBroadcastStatus = 'connecting' | 'ready' | 'unavailable' | 'inactive'

export type PrivateBroadcastScope = {
  accountId: string
  authRole: 'authenticated'
  profileRole: PrivateBroadcastRole
  profileActive: boolean
  branchId: string | null
  branchActive: boolean
  topics: readonly string[]
}

type SubscriptionOptions = {
  client: PrivateBroadcastClient
  scope: PrivateBroadcastScope
  topics: readonly string[]
  requestRefresh: () => Promise<void>
  onError: (error: Error) => void
  onStatus: (status: PrivateBroadcastStatus) => void
  onScopeLost: () => void
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
const branchTopic = /^swiftpress:branch:([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/
const customerNotificationTopic = /^swiftpress:notification:customer:([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/
const staffNotificationTopic = /^swiftpress:notification:staff:([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/
const seenLimit = 256

/** Client-side preflight only. Package A RLS remains the final channel authority. */
export function authorizedPrivateTopics(scope: PrivateBroadcastScope | null): string[] {
  if (!scope || scope.authRole !== 'authenticated' || !scope.profileActive || !uuid.test(scope.accountId)) return []
  if (!['customer', 'branch_admin', 'super_admin'].includes(scope.profileRole)) return []
  const topics = [...new Set(scope.topics)]
  if (topics.length === 0) return []
  for (const topic of topics) {
    const customer = customerNotificationTopic.exec(topic)?.[1]
    if (customer) {
      if (scope.profileRole !== 'customer' || customer !== scope.accountId) return []
      continue
    }
    const staff = staffNotificationTopic.exec(topic)?.[1]
    if (staff) {
      if (scope.profileRole === 'customer' || staff !== scope.accountId) return []
      continue
    }
    if (scope.profileRole === 'customer') return []
    if (topic === 'swiftpress:configuration') {
      if (scope.profileRole === 'branch_admin' && (!scope.branchActive || !scope.branchId || !uuid.test(scope.branchId))) return []
      continue
    }
    if (topic === 'swiftpress:super') {
      if (scope.profileRole !== 'super_admin') return []
      continue
    }
    const branch = branchTopic.exec(topic)?.[1]
    if (!branch || !scope.branchActive || scope.branchId !== branch) return []
  }
  if (scope.profileRole === 'branch_admin' && (!scope.branchActive || !scope.branchId || !uuid.test(scope.branchId))) return []
  return topics
}

export function privateBroadcastScopeKey(scope: PrivateBroadcastScope | null): string | null {
  const topics = authorizedPrivateTopics(scope)
  if (!scope || topics.length === 0) return null
  return JSON.stringify([scope.accountId, scope.authRole, scope.profileRole,
    scope.profileActive, scope.branchId, scope.branchActive, topics])
}

function validInvalidation(topic: string, message: unknown): string | null {
  if (!message || typeof message !== 'object') return null
  const payload = (message as { payload?: unknown }).payload
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) return null
  const fields = payload as Record<string, unknown>
  if (Object.keys(fields).sort().join(',') !== 'event_id,feature,id'
    || typeof fields.id !== 'string' || !uuid.test(fields.id)
    || typeof fields.event_id !== 'string' || !uuid.test(fields.event_id)) return null
  const feature = fields.feature
  if (topic === 'swiftpress:configuration' && feature === 'configuration') return `configuration:${fields.event_id}`
  if (topic === 'swiftpress:super' && (feature === 'inventory' || feature === 'transfer' || feature === 'orders')) return `${feature}:${fields.event_id}`
  if (branchTopic.test(topic) && (feature === 'inventory' || feature === 'transfer' || feature === 'orders')) return `${feature}:${fields.event_id}`
  if ((customerNotificationTopic.test(topic) || staffNotificationTopic.test(topic)) && feature === 'notifications') return `notifications:${fields.event_id}`
  return null
}

/** Owns one authorization scope. Realtime messages only request protected re-reads. */
export class PrivateBroadcastSubscription {
  private readonly options: SubscriptionOptions
  private readonly channels: ReturnType<PrivateBroadcastClient['channel']>[] = []
  private readonly readyTopics = new Set<string>()
  private readonly seen = new Set<string>()
  private readonly seenOrder: string[] = []
  private authSubscription: { unsubscribe: () => void } | null = null
  private started = false
  private disposed = false
  private wasReady = false
  private needsCatchup = false
  private catchupQueued = false
  private consecutiveChannelFailures = 0

  constructor(options: SubscriptionOptions) { this.options = options }

  async start(): Promise<void> {
    if (this.started || this.disposed) return
    this.started = true
    const { client, scope, topics } = this.options
    const allowed = authorizedPrivateTopics(scope)
    if (allowed.length === 0 || allowed.length !== topics.length
      || allowed.some((topic, index) => topic !== topics[index])) {
      this.fail()
      return
    }
    try {
      this.authSubscription = client.auth.onAuthStateChange((event, session) => {
        if (event === 'INITIAL_SESSION') return
        if (!session || session.user.id !== scope.accountId) this.loseScope()
      }).data.subscription
    } catch {
      this.fail()
      return
    }
    // Supabase browser auth may change while SSR-derived scope is still mounted.
    // Validate the current user AND the session used by Realtime before joining.
    // The database's private-channel RLS remains the final authority.
    let userId: string | undefined
    let sessionId: string | undefined
    try {
      const { data, error } = await client.auth.getUser()
      if (error) throw error
      userId = data.user?.id
      if (this.disposed) return
      const { data: current, error: sessionError } = await client.auth.getSession()
      if (sessionError) throw sessionError
      sessionId = current.session?.user.id
      if (!current.session?.access_token) {
        this.loseScope()
        return
      }
      if (userId !== scope.accountId || sessionId !== scope.accountId) {
        this.loseScope()
        return
      }
      // Synchronize the exact currently selected account JWT with channel joins.
      // Otherwise the socket can retain a previous user's token after account switch.
      await client.realtime.setAuth(current.session.access_token)
    } catch {
      if (!this.disposed) this.fail()
      return
    }
    if (this.disposed) return
    if (userId !== scope.accountId || sessionId !== scope.accountId) {
      this.loseScope()
      return
    }
    try {
      for (const topic of topics) {
        if (this.disposed) return
        const channel = client.channel(topic, { config: { private: true } })
        this.channels.push(channel)
        channel.on('broadcast', { event: 'invalidate' }, (message) => this.onInvalidation(topic, message))
        channel.subscribe((status) => {
          if (this.disposed) return
          if (status === 'SUBSCRIBED') {
            this.consecutiveChannelFailures = 0
            if (this.readyTopics.has(topic)) return
            this.readyTopics.add(topic)
            if (this.readyTopics.size === topics.length) {
              this.options.onStatus('ready')
              if (this.wasReady || this.needsCatchup) this.queueCatchup()
              this.wasReady = true
              this.needsCatchup = false
            }
          } else if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT' || status === 'CLOSED') {
            this.readyTopics.delete(topic)
            this.needsCatchup = true
            this.fail()
            // An RLS-denied/private-scope join can be retried indefinitely by
            // Realtime. Bound failures per mounted scope; a fresh navigation
            // must re-authorize rather than retry a stale identity forever.
            this.consecutiveChannelFailures += 1
            if (this.consecutiveChannelFailures >= 5) this.dispose()
          }
        })
      }
    } catch {
      if (!this.disposed) {
        this.fail()
        this.dispose()
      }
    }
  }

  dispose(): void {
    if (this.disposed) return
    this.disposed = true
    this.authSubscription?.unsubscribe()
    for (const channel of this.channels) void this.options.client.removeChannel(channel).catch(() => {})
    this.channels.length = 0
    this.readyTopics.clear()
    this.seen.clear()
    this.seenOrder.length = 0
  }

  private loseScope(): void {
    if (this.disposed) return
    this.dispose()
    this.options.onScopeLost()
  }

  private fail(): void {
    try { this.options.onStatus('unavailable') } catch { /* Status reporting cannot break cleanup. */ }
    try { this.options.onError(new Error('Private Broadcast subscription unavailable')) } catch { /* Error reporting is best effort. */ }
  }

  private queueCatchup(): void {
    if (this.catchupQueued) return
    this.catchupQueued = true
    queueMicrotask(() => {
      this.catchupQueued = false
      if (!this.disposed && this.readyTopics.size === this.options.topics.length) {
        void this.options.requestRefresh().catch(() => {})
      }
    })
  }

  private onInvalidation(topic: string, message: unknown): void {
    if (this.disposed || !this.readyTopics.has(topic)) return
    const key = validInvalidation(topic, message)
    if (!key || this.seen.has(key)) return
    this.seen.add(key)
    this.seenOrder.push(key)
    if (this.seenOrder.length > seenLimit) this.seen.delete(this.seenOrder.shift()!)
    void this.options.requestRefresh().catch(() => {})
  }
}
