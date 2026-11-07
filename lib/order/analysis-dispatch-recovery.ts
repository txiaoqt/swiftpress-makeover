// One browser-owned retry per active analysis request. No recurring timer.
export function scheduleAnalysisDispatchRetry(options: {
  recover: () => Promise<unknown>
  schedule: (callback: () => void, delay: number) => number
  cancel: (timer: number) => void
}) {
  let stopped = false
  const timer = options.schedule(() => {
    if (!stopped) void options.recover().catch(() => undefined)
  }, 30_000)
  return () => { stopped = true; options.cancel(timer) }
}
