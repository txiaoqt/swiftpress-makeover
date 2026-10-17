'use client'

import { useEffect, useLayoutEffect, useRef, useState } from 'react'

import { authorizedPrivateTopics, privateBroadcastScopeKey, PrivateBroadcastSubscription } from './private-broadcast'
import type { PrivateBroadcastClient, PrivateBroadcastScope, PrivateBroadcastStatus } from './private-broadcast'
import type { SyncRefresh, SyncRefreshErrorHandler } from './types'
import { useSyncRefresh } from './use-sync-refresh'

/** B1 infrastructure only. Callers supply a protected-read refresh and must honor its AbortSignal. */
export function usePrivateBroadcastRefresh(
  client: PrivateBroadcastClient,
  scope: PrivateBroadcastScope | null,
  refresh: SyncRefresh,
  onError: SyncRefreshErrorHandler,
): PrivateBroadcastStatus {
  const key = privateBroadcastScopeKey(scope)
  const latest = useRef({ scope, refresh, onError })
  const scopeAbort = useRef<AbortController | null>(null)
  useLayoutEffect(() => { latest.current = { scope, refresh, onError } })
  const [state, setState] = useState<{ key: string | null; status: PrivateBroadcastStatus }>({ key: null, status: 'inactive' })
  const requestRefresh = useSyncRefresh(key, (signal) => {
    const guard = scopeAbort.current
    if (!guard || guard.signal.aborted) return
    return latest.current.refresh(AbortSignal.any([signal, guard.signal]))
  }, (error) => latest.current.onError(error))

  useEffect(() => {
    const currentScope = latest.current.scope
    if (!key || !currentScope) return
    const guard = new AbortController()
    scopeAbort.current = guard
    const subscription = new PrivateBroadcastSubscription({
      client, scope: currentScope, topics: authorizedPrivateTopics(currentScope), requestRefresh,
      onError: (error) => { void Promise.resolve(latest.current.onError(error)).catch(() => {}) },
      onStatus: (status) => setState({ key, status }),
      onScopeLost: () => { guard.abort(); setState({ key, status: 'inactive' }) },
    })
    void subscription.start()
    return () => {
      guard.abort()
      subscription.dispose()
      if (scopeAbort.current === guard) scopeAbort.current = null
    }
  }, [client, key, requestRefresh])

  return key === null ? 'inactive' : state.key === key ? state.status : 'connecting'
}
