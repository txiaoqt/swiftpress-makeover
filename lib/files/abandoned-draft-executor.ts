import type { CleanupBatch, CleanupPort, CleanupResult } from './lifecycle-core'
import { parseAbandonedDraftBatch, type AbandonedDraftLimits } from './abandoned-draft-contract'

export type AbandonedDraftCleanupPort = CleanupPort & {
  /** Capability of a separately reviewed independent verifier, never an object
   * metadata probe or a browser/application success receipt. */
  verificationAvailable(signal: AbortSignal): Promise<boolean>
}

/** CP03A owns its physical-attempt transport. Original CP03 stays unchanged. */
export async function executeAbandonedDraftCleanup(port: AbandonedDraftCleanupPort, limits: AbandonedDraftLimits): Promise<CleanupResult> {
  const started = performance.now()
  const signal = AbortSignal.timeout(limits.durationMs)
  let batch: CleanupBatch | null = null
  try {
    // Check before claiming work or sending ANY destructive Storage request.
    // The production adapter is hard-disabled until a real verifier exists.
    if (!await port.verificationAvailable(signal)) return { status: 'unavailable', files: 0, objects: 0 }
    batch = parseAbandonedDraftBatch(await port.claim('due', signal), limits)
    if (!batch) return { status: 'unavailable', files: 0, objects: 0 }
    if (!batch.claims.length) return { status: 'idle', files: 0, objects: 0 }
    const checked = parseAbandonedDraftBatch(await port.recheck(batch, signal), limits)
    if (!checked || checked.execution_id !== batch.execution_id || checked.claims.length !== batch.claims.length ||
      checked.claims.some((claim, index) => {
        const previous = batch!.claims[index]
        const stable = (row: typeof claim) => { const copy = { ...row }; delete (copy as Partial<typeof claim>).database_now; delete (copy as Partial<typeof claim>).lease_until; return copy }
        return Date.parse(claim.database_now) < Date.parse(previous.database_now) ||
          Date.parse(claim.lease_until) - Date.parse(claim.database_now) < 60_000 + performance.now() - started ||
          JSON.stringify(stable(claim)) !== JSON.stringify(stable(previous))
      })) throw new Error('Cleanup authority changed')
    batch = checked
    signal.throwIfAborted()
    const objects = new Map(batch.claims.flatMap((claim) => claim.objects.map((object) => [object.path, object] as const)))
    const paths = [...objects.values()].filter((object) => object.object_id !== null).map((object) => object.path)
    if (paths.length && !await port.remove(paths, signal)) throw new Error('Storage deletion pending')
    for (const object of objects.values()) {
      signal.throwIfAborted()
      if (!await port.absent(object.path, signal)) throw new Error('Physical absence unconfirmed')
    }
    if (!await port.finalize(batch, signal)) throw new Error('Finalization pending')
    return { status: 'finalized', files: batch.claims.length, objects: objects.size }
  } catch {
    let recovery: 'registered' | 'lease_recovery_required' | undefined
    if (batch?.claims.length) {
      try { await port.retry(batch, AbortSignal.timeout(5_000)); recovery = 'registered' }
      catch { recovery = 'lease_recovery_required' }
    }
    return { status: 'retryable', files: batch?.claims.length ?? 0, objects: 0,
      ...(recovery ? { retry_registration: recovery } : {}) }
  }
}
