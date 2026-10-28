import type { RegisteredCustomerAnalysisObservationState } from './registered-customer-analysis-observation'

type AnalysisStatus = Exclude<RegisteredCustomerAnalysisObservationState, 'idle'>
export type RegisteredCustomerAnalysisStatus = {
  submission_id: string
  files: Array<{ file_id: string; analysis: null | { status: AnalysisStatus } }>
}
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
function record(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}
export function parseRegisteredCustomerAnalysisStatus(value: unknown): RegisteredCustomerAnalysisStatus | null {
  if (!record(value) || Object.keys(value).length !== 2 || typeof value.submission_id !== 'string' || !uuid.test(value.submission_id) || !Array.isArray(value.files)) return null
  const ids = new Set<string>()
  for (const file of value.files) {
    if (!record(file) || Object.keys(file).length !== 2 || typeof file.file_id !== 'string' || !uuid.test(file.file_id) || ids.has(file.file_id)) return null
    ids.add(file.file_id)
    if (file.analysis !== null && (!record(file.analysis) || Object.keys(file.analysis).length !== 1 || !['queued', 'processing', 'completed', 'failed'].includes(String(file.analysis.status)))) return null
  }
  return value as RegisteredCustomerAnalysisStatus
}

// One request per observer at a time, with a shared guard across effect replacement.
export function observeRegisteredCustomerAnalysis(options: {
  submissionId: string
  inFlight: { current: boolean }
  read: (signal: AbortSignal) => Promise<unknown>
  onStatus: (status: RegisteredCustomerAnalysisStatus) => boolean
  schedule: (callback: () => void, delay: number) => number
  clear: (timer: number) => void
}) {
  let stopped = false
  let timer: number | null = null
  let failures = 0
  const controller = new AbortController()
  function schedule(delay: number) {
    if (!stopped) timer = options.schedule(() => { void tick() }, delay)
  }
  async function tick() {
    if (stopped) return
    if (options.inFlight.current) { schedule(10_000); return }
    options.inFlight.current = true
    try {
      const data = await options.read(controller.signal)
      if (stopped) return
      const status = parseRegisteredCustomerAnalysisStatus(data)
      if (!status || status.submission_id !== options.submissionId) throw new Error('Invalid analysis status')
      failures = 0
      if (options.onStatus(status)) schedule(10_000)
    } catch {
      if (!stopped) {
        failures = Math.min(failures + 1, 3)
        schedule([20_000, 40_000, 60_000][failures - 1])
      }
    } finally {
      options.inFlight.current = false
    }
  }
  void tick()
  return () => {
    stopped = true
    controller.abort()
    if (timer !== null) options.clear(timer)
  }
}
