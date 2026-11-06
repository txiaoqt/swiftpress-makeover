/** One global destructive request budget, including ambiguous/lost requests. */
export function oneObjectRemoval() {
  let used = false
  return <T, R>(remove: (claim: T) => Promise<R>) => async (claim: T): Promise<R> => {
    if (used) throw new Error('Invocation deletion budget exhausted')
    used = true
    return remove(claim)
  }
}

type Result = { status: string; objects: number }
type Run = (() => Promise<Result>) | null

/** The database persists alternating priority. Only a truly idle category may
 * fall through; errors, protection changes and uncertainty stop this pass. */
export async function runAutomaticCleanup(preferred: 'retention' | 'eventual', retention: Run, eventual: Run, signal: AbortSignal) {
  const runs = preferred === 'retention' ? [retention, eventual] : [eventual, retention]
  for (const run of runs) {
    if (!run) continue
    signal.throwIfAborted()
    const result = await run()
    if (result.status !== 'idle' || result.objects !== 0) return result
  }
  return { status: 'idle', objects: 0 }
}
