export type GuestAnalysisObservationState =
  | 'idle'
  | 'queued'
  | 'processing'
  | 'completed'
  | 'failed'

export type GuestAnalysisStatusResponse =
  | { state: GuestAnalysisObservationState }
  | { state: 'expired' }

export function guestAnalysisObservationState(
  results: { files: Array<{ analysis: null | { status: Exclude<GuestAnalysisObservationState, 'idle'> } }> },
): GuestAnalysisObservationState {
  if (results.files.some((file) => file.analysis?.status === 'failed')) return 'failed'
  if (results.files.length > 0 && results.files.every((file) => file.analysis?.status === 'completed')) return 'completed'
  if (results.files.some((file) => file.analysis?.status === 'processing')) return 'processing'
  if (results.files.some((file) => file.analysis?.status === 'queued')) return 'queued'
  return 'idle'
}

type ObservationOptions = {
  readStatus: (signal: AbortSignal) => Promise<GuestAnalysisStatusResponse>
  onState: (state: GuestAnalysisObservationState) => void
  onCompleted: () => void
  onExpired: () => void
  onUnavailable?: () => void
  initiallyObservedActive?: boolean
  normalIntervalMs?: number
  errorIntervalMs?: number
  schedule?: (callback: () => void, delay: number) => ReturnType<typeof setTimeout>
  cancel?: (handle: ReturnType<typeof setTimeout>) => void
}

export function createGuestAnalysisObserver(options: ObservationOptions) {
  let consecutiveErrors = 0
  let stopped = false
  let inFlight = false
  let observedActive = options.initiallyObservedActive === true
  let navigationStarted = false
  let timer: ReturnType<typeof setTimeout> | null = null
  let controller: AbortController | null = null
  const schedule = options.schedule ?? ((callback, delay) => setTimeout(callback, delay))
  const cancel = options.cancel ?? ((handle) => clearTimeout(handle))
  const normalIntervalMs = options.normalIntervalMs ?? 1500
  const errorIntervalMs = options.errorIntervalMs ?? 5000

  function stop() {
    stopped = true
    controller?.abort()
    if (timer !== null) cancel(timer)
    timer = null
  }

  function scheduleNext(intervalMs: number) {
    if (!stopped && timer === null) {
      timer = schedule(() => {
        timer = null
        void observe()
      }, intervalMs)
    }
  }

  async function observe() {
    if (stopped || inFlight) return
    inFlight = true
    controller = new AbortController()
    try {
      const result = await options.readStatus(controller.signal)
      if (stopped) return
      consecutiveErrors = 0
      if (result.state === 'expired') {
        stop()
        options.onExpired()
        return
      }
      options.onState(result.state)
      if (result.state === 'queued' || result.state === 'processing') {
        observedActive = true
        scheduleNext(normalIntervalMs)
        return
      }
      if (result.state === 'completed' && observedActive && !navigationStarted) {
        navigationStarted = true
        stop()
        options.onCompleted()
        return
      }
      stop()
    } catch {
      if (!stopped) {
        consecutiveErrors += 1
        if (consecutiveErrors >= 3) { stop(); options.onUnavailable?.() }
        else scheduleNext(errorIntervalMs)
      }
    } finally {
      inFlight = false
      controller = null
    }
  }

  return {
    start() { void observe() },
    stop,
    isInFlight: () => inFlight,
    hasObservedActive: () => observedActive,
    hasStartedNavigation: () => navigationStarted,
  }
}
