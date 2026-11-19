export type UnifiedRefreshPhase = 'idle' | 'pending' | 'stalled'

/** A route response is not a React commit. Only the caller's committed projection ends a flight. */
export function createUnifiedRefreshFlight(refresh: () => void, notify: (phase: UnifiedRefreshPhase) => void) {
  let baseline: object | null = null
  let dispatch: ReturnType<typeof setTimeout> | undefined
  let deadline: ReturnType<typeof setTimeout> | undefined
  const clear = () => { clearTimeout(dispatch); clearTimeout(deadline) }
  return {
    request(committed: object) {
      if (baseline) return false
      baseline = committed
      notify('pending')
      // Leave the Server Action/form continuation before dispatching a new router action.
      dispatch = setTimeout(() => {
        try { refresh() } catch { clearTimeout(deadline); notify('stalled') }
      }, 0)
      // This timer never authorizes a quotation or retries a mutation/refresh.
      deadline = setTimeout(() => notify('stalled'), 15_000)
      return true
    },
    committed(projection: object) {
      if (!baseline || projection === baseline) return
      clear(); baseline = null; notify('idle')
    },
    dispose() { clear(); baseline = null },
  }
}
