'use client'
import { startTransition, useEffect, useRef } from 'react'
import { scheduleAnalysisDispatchRetry } from './analysis-dispatch-recovery'

export function useAnalysisDispatchRecovery(submissionId: string, pending: boolean,
  requestCycle: number, recover: (submissionId: string, queuedOnly?: boolean) => Promise<unknown>) {
  const attempted = useRef('')
  // On navigation/return, the server admits only already-requested unfinished
  // analyses. An ordinary upload with no analysis identity cannot start work.
  useEffect(() => {
    startTransition(async () => { await recover(submissionId).catch(() => undefined) })
  }, [submissionId, recover])
  useEffect(() => {
    const key = `${submissionId}:${requestCycle}`
    if (!pending || attempted.current === key) return
    return scheduleAnalysisDispatchRetry({
      recover: () => new Promise<void>((resolve) => {
        attempted.current = key
        startTransition(async () => {
          await recover(submissionId, true).catch(() => undefined)
          resolve()
        })
      }),
      schedule: (callback, delay) => window.setTimeout(callback, delay),
      cancel: (timer) => window.clearTimeout(timer),
    })
  }, [submissionId, pending, requestCycle, recover])
}
