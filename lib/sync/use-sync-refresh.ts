'use client'

import { useCallback, useLayoutEffect, useRef } from 'react'

import { RefreshController } from './refresh-controller'
import type { SyncRefresh, SyncRefreshErrorHandler } from './types'

/** A null scope disables requests. Include authorization and identity in the scope.
 * Call request from normal events after commit, never during layout transitions.
 * Consumers must check the abort signal before applying awaited results.
 */
export function useSyncRefresh(
  scope: string | null,
  refresh: SyncRefresh,
  onError: SyncRefreshErrorHandler,
): () => Promise<void> {
  const latest = useRef({ refresh, onError })
  const controller = useRef<{ scope: string; value: RefreshController } | null>(null)

  useLayoutEffect(() => {
    latest.current = { refresh, onError }
  })

  useLayoutEffect(() => {
    if (scope === null) return
    const value = new RefreshController(
      (signal) => {
        if (signal.aborted) return
        return latest.current.refresh(signal)
      },
      (error) => latest.current.onError(error),
    )
    const entry = { scope, value }
    controller.current = entry
    return () => {
      value.dispose()
      if (controller.current === entry) controller.current = null
    }
  }, [scope])

  return useCallback(() => {
    const entry = controller.current
    if (!entry) return Promise.resolve()
    return entry.value.request()
  }, [])
}
