const canonicalUuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

const analysisCycleStoragePrefix =
  'swiftpress:registered-customer-analysis-cycle:'
const armedAnalysisCycleValue = 'armed'

type AnalysisCycleStorage = Pick<
  Storage,
  'getItem' | 'setItem' | 'removeItem'
>

function analysisCycleStorageKey(
  submissionId: string,
) {
  return canonicalUuidPattern.test(submissionId)
    ? `${analysisCycleStoragePrefix}${submissionId}`
    : null
}

export function armRegisteredCustomerAnalysisCycle(
  submissionId: string,
  storage: AnalysisCycleStorage = window.sessionStorage,
) {
  const key = analysisCycleStorageKey(submissionId)
  if (!key) return false

  try {
    storage.setItem(key, armedAnalysisCycleValue)
    return true
  } catch {
    return false
  }
}

export function isRegisteredCustomerAnalysisCycleArmed(
  submissionId: string,
  storage: AnalysisCycleStorage = window.sessionStorage,
) {
  const key = analysisCycleStorageKey(submissionId)
  if (!key) return false

  try {
    return storage.getItem(key) === armedAnalysisCycleValue
  } catch {
    return false
  }
}

export function consumeRegisteredCustomerAnalysisCycle(
  submissionId: string,
  storage: AnalysisCycleStorage = window.sessionStorage,
) {
  const key = analysisCycleStorageKey(submissionId)
  if (!key) return

  try {
    storage.removeItem(key)
  } catch {
    // Presentation-only state must never block the order workflow.
  }
}
