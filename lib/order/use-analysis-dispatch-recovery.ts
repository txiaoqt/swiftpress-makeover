'use client'
import { startTransition, useCallback, useEffect, useRef, useState } from 'react'
import { activeAnalysisRecoveryDelays, scheduleAnalysisDispatchRetry } from './analysis-dispatch-recovery'

export function useAnalysisDispatchRecovery(submissionId: string, pending: boolean,
  requestCycle: number, recover: (submissionId: string, queuedOnly?: boolean, reconcileCompleted?: boolean) => Promise<unknown>,
  onAdmitted?: () => void, fileSet = '', enabled = true,
  reconciliation?: { pending: boolean; onResult: (pending: boolean) => void }) {
  const onAdmittedRef = useRef(onAdmitted)
  useEffect(() => { onAdmittedRef.current = onAdmitted }, [onAdmitted])
  const reconciliationRef = useRef(reconciliation)
  useEffect(() => { reconciliationRef.current = reconciliation }, [reconciliation])
  const active = pending || reconciliation?.pending === true
  const progress = useRef({ key: '', next: 0 })
  const inFlight = useRef<Promise<unknown> | null>(null)
  const [exhaustedKey, setExhaustedKey] = useState<string | null>(null)
  const key = `${submissionId}:${fileSet}:${requestCycle}`
  const acceptResult = useCallback((result: unknown, requestKey: string) => {
    if (progress.current.key !== requestKey) return
    if (result === true) {
      reconciliationRef.current?.onResult(false)
      onAdmittedRef.current?.()
    } else if (result && typeof result === 'object' && 'reconciliationPending' in result &&
        typeof result.reconciliationPending === 'boolean') {
      reconciliationRef.current?.onResult(result.reconciliationPending)
      if ('changed' in result && result.changed === true) onAdmittedRef.current?.()
    }
  }, [])
  useEffect(() => {
    if (progress.current.key !== key) progress.current = { key, next: 0 }
  }, [key])
  useEffect(() => {
    if (!enabled || inFlight.current) return
    const requestKey = progress.current.key
    let disposed = false
    startTransition(async () => {
      // Return-time delivery check does not compete with automatic admission.
      // Later bounded attempts can reconcile requests interrupted before queueing.
      const request = Promise.resolve().then(() => recover(submissionId, true, reconciliationRef.current?.pending))
        .then(result => { if (!disposed) acceptResult(result, requestKey) }).catch(() => undefined)
      inFlight.current = request
      try { await request } finally { if (inFlight.current === request) inFlight.current = null }
    })
    return () => { disposed = true }
  }, [submissionId, recover, enabled, acceptResult])
  useEffect(() => {
    if (!enabled || !active) return
    let disposed = false
    const stop = scheduleAnalysisDispatchRetry({
      progress: progress.current,
      recover: async (queuedOnly) => {
        while (inFlight.current) await inFlight.current
        if (disposed || progress.current.key !== key) return
        const request = Promise.resolve().then(() => recover(submissionId, queuedOnly, reconciliationRef.current?.pending)).then(result => {
          if (!disposed) acceptResult(result, key)
          return result
        }).catch(() => undefined)
        inFlight.current = request
        try { await request } finally {
          if (inFlight.current === request) inFlight.current = null
          if (!disposed && progress.current.key === key && progress.current.next >= activeAnalysisRecoveryDelays.length) setExhaustedKey(key)
        }
      },
      schedule: (callback, delay) => window.setTimeout(callback, delay),
      cancel: (timer) => window.clearTimeout(timer),
    })
    return () => { disposed = true; stop() }
  }, [submissionId, active, requestCycle, recover, key, enabled, acceptResult])
  return enabled && active && exhaustedKey === key
}
