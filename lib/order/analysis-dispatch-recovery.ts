// Bounded recovery of an active request; never scan idle database jobs.
export const activeAnalysisRecoveryDelays = [30_000, 120_000, 150_000, 150_000] as const

export function scheduleAnalysisDispatchRetry(options: {
  recover: (queuedOnly?: boolean) => Promise<unknown>
  schedule: (callback: () => void, delay: number) => number
  cancel: (timer: number) => void
  progress?: { next: number }
}) {
  const progress = options.progress ?? { next: 0 }
  const delays = options.progress ? activeAnalysisRecoveryDelays : [30_000]
  let stopped = false
  let timer: number | null = null
  function scheduleNext() {
    if (stopped || progress.next >= delays.length) return
    timer = options.schedule(() => {
      timer = null
      if (stopped) return
      const queuedOnly = progress.next++ === 0
      void options.recover(queuedOnly).catch(() => undefined).finally(scheduleNext)
    }, delays[progress.next])
  }
  scheduleNext()
  return () => { stopped = true; if (timer !== null) options.cancel(timer) }
}
