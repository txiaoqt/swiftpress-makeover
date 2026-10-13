'use client'

import { startTransition, useCallback, useEffect, useRef, useState } from 'react'

import { loadStaffNotificationRefreshAction } from '../../app/notifications/actions'
import { useSyncRefresh } from '../sync/use-sync-refresh'
import { staffNotificationError, staffNotificationScopeKey, staffRefreshSnapshot, type StaffNotificationRefresh } from './staff-refresh'

export function useStaffNotificationRefresh(initial: StaffNotificationRefresh) {
  const key = staffNotificationScopeKey(initial.scope)
  const generation = useRef(0)
  const runningGeneration = useRef(0)
  const [refreshed, setRefreshed] = useState<{ key: string; initial: StaffNotificationRefresh; value: StaffNotificationRefresh['snapshot'] } | null>(null)
  const [loadingKey, setLoadingKey] = useState<string | null>(null)

  const requestRefresh = useSyncRefresh(key, async (signal) => {
    const started = generation.current
    runningGeneration.current = started
    const result = await loadStaffNotificationRefreshAction(initial.scope.role)
    if (signal.aborted || started !== generation.current) return
    setRefreshed({ key, initial, value: staffRefreshSnapshot(initial.scope, result) })
  }, () => {
    if (runningGeneration.current === generation.current) {
      setRefreshed({ key, initial, value: staffNotificationError })
    }
  })

  useEffect(() => () => { generation.current += 1 }, [key])

  const open = useCallback(() => {
    const requested = ++generation.current
    setLoadingKey(key)
    startTransition(() => {
      void requestRefresh().then(() => {
        if (generation.current === requested) setLoadingKey(null)
      })
    })
  }, [key, requestRefresh])

  const close = useCallback(() => {
    generation.current += 1
    setLoadingKey(null)
  }, [])

  return {
    snapshot: refreshed?.key === key && refreshed.initial === initial ? refreshed.value : initial.snapshot,
    loading: loadingKey === key,
    open,
    close,
  }
}
