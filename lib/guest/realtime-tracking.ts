export type GuestLease = { token: string; topic: string; expiresAt: number }
type Connection = { close(): void; renew(token: string): Promise<void> }
export type GuestTrackingDependencies = {
  authorize(signal: AbortSignal): Promise<GuestLease | 'ended' | null>
  connect(lease: GuestLease, event: (payload: unknown) => void, state: (ready: boolean) => void): Connection
  refresh(): void | Promise<void>
  ready(value: boolean): void
  ended(): void
  now(): number
}

/** One scope, one connection, one in-flight authorization. Timers are bounded
 * leases/retries and the pre-existing fallback, never recurring order reads while live.
 */
export function startGuestTracking(orderId: string, deps: GuestTrackingDependencies) {
  let disposed = false
  let live = false
  let generation = 0
  let connection: Connection | undefined
  let timer: ReturnType<typeof setTimeout> | undefined
  let flush: ReturnType<typeof setTimeout> | undefined
  let expiry: ReturnType<typeof setTimeout> | undefined
  let lastRefresh = -Infinity
  let attempts = 0
  let refreshing = false
  let trailing = false
  const abort = new AbortController()
  const seen = new Set<string>()
  const ready = (value: boolean) => {
    if (disposed) return
    live = value
    deps.ready(value)
    if (value) refresh()
  }
  const refresh = () => {
    if (disposed || flush) return
    if (refreshing) { trailing = true; return }
    flush = setTimeout(async () => {
      flush = undefined
      if (disposed) return
      refreshing = true
      lastRefresh = deps.now()
      try { await deps.refresh() } catch { /* A later hint/fallback may retry. */ }
      finally {
        refreshing = false
        if (trailing && !disposed) { trailing = false; refresh() }
      }
    }, Math.max(250, 2_000 - (deps.now() - lastRefresh)))
  }
  const stopConnection = () => {
    generation++
    clearTimeout(expiry)
    connection?.close()
    connection = undefined
    ready(false)
  }
  const authorize = async () => {
    if (disposed) return
    if (!live && ++attempts > 3) { stopConnection(); return }
    if (live) attempts = 0
    let lease: GuestLease | 'ended' | null = null
    try { lease = await deps.authorize(abort.signal) } catch { /* Fallback remains active. */ }
    if (disposed) return
    if (lease === 'ended') { ready(false); dispose(); deps.ended(); return }
    if (!lease || lease.topic !== `swiftpress:guest:order:${orderId}` ||
      typeof lease.token !== 'string' || !lease.token || !Number.isFinite(lease.expiresAt) || lease.expiresAt - deps.now() < 5_000 ||
      lease.expiresAt - deps.now() > 60_000) {
      stopConnection()
      // At most three startup/recovery requests per mounted view; no endless retry loop.
      if (attempts < 3) timer = setTimeout(authorize, Math.max(1, attempts) * 30_000)
      return
    }
    try {
      if (connection) await connection.renew(lease.token)
      else {
        const joinedGeneration = ++generation
        connection = deps.connect(lease, payload => {
          if (disposed || joinedGeneration !== generation || !live || !payload || typeof payload !== 'object') return
          const hint = payload as Record<string, unknown>
          if (hint.feature !== 'orders' || typeof hint.event_id !== 'string' ||
            !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(hint.event_id) ||
            seen.has(hint.event_id)) return
          seen.add(hint.event_id)
          if (seen.size > 128) seen.delete(seen.values().next().value!)
          refresh()
        }, value => { if (joinedGeneration === generation) ready(value) })
      }
      if (disposed) { connection?.close(); return }
      clearTimeout(expiry)
      expiry = setTimeout(stopConnection, Math.max(0, lease.expiresAt - deps.now()))
      timer = setTimeout(authorize, Math.max(5_000, lease.expiresAt - deps.now() - 10_000))
    } catch {
      stopConnection()
      if (attempts < 3) timer = setTimeout(authorize, Math.max(1, attempts) * 30_000)
    }
  }
  // Preserves previous compatibility refresh; skipped while private connection is ready.
  const fallback = setInterval(() => { if (!live) refresh() }, 15_000)
  function dispose() {
    if (disposed) return
    disposed = true
    abort.abort()
    clearTimeout(timer); clearTimeout(flush); clearTimeout(expiry); clearInterval(fallback)
    connection?.close()
    seen.clear()
  }
  void authorize()
  return dispose
}
