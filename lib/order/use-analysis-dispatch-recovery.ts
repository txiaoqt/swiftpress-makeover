'use client'
import { startTransition, useEffect, useRef, useState } from 'react'
import { activeAnalysisRecoveryDelays, scheduleAnalysisDispatchRetry } from './analysis-dispatch-recovery'

export function useAnalysisDispatchRecovery(submissionId: string, pending: boolean,
  requestCycle: number, recover: (submissionId: string, queuedOnly?: boolean) => Promise<unknown>) {
  const progress = useRef({ key: '', next: 0 })
  const inFlight = useRef<Promise<unknown> | null>(null)
  const [exhaustedKey, setExhaustedKey] = useState<string | null>(null)
  const key = `${submissionId}:${requestCycle}`
  useEffect(() => {
    if (inFlight.current) return
    startTransition(async () => {
      const request = Promise.resolve().then(() => recover(submissionId)).catch(() => undefined)
      inFlight.current = request
      try { await request } finally { if (inFlight.current === request) inFlight.current = null }
    })
  }, [submissionId, recover])
  useEffect(() => {
    if (progress.current.key !== key) progress.current = { key, next: 0 }
    if (!pending) return
    let disposed = false
    const stop = scheduleAnalysisDispatchRetry({
      progress: progress.current,
      recover: async (queuedOnly) => {
        while (inFlight.current) await inFlight.current
        if (disposed || progress.current.key !== key) return
        const request = Promise.resolve().then(() => recover(submissionId, queuedOnly)).catch(() => undefined)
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
  }, [submissionId, pending, requestCycle, recover, key])
  return pending && exhaustedKey === key
}
