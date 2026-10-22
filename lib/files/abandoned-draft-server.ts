import 'server-only'

import { createAdminClient } from '../supabase/admin'
import { parseReconciliationObservation } from './abandoned-draft-reconciliation'
import { discoverStorageBucket } from './abandoned-draft-storage-discovery'
import { executeEventualCleanup } from './abandoned-draft-eventual-cleanup'
import { executeAbandonedDraftCleanup, type AbandonedDraftCleanupPort } from './abandoned-draft-executor'
import { ABANDONED_DRAFT_LIMITS, parseAbandonedDraftBatch, parseAbandonedDraftCoordination,
  readAbandonedDraftLimits } from './abandoned-draft-contract'

/** Disabled by default. Database contracts exclusively establish authority.
 * Missing, denied, or malformed contracts never fall back to legacy Guest,
 * cancellation, completed-order, or historical cleanup RPCs.
 */
export async function runAbandonedDraftCoordinator() {
  const deletionEnabled = process.env.SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED === 'true'
  if (!deletionEnabled && process.env.SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED !== 'true') {
    return { status: 'disabled', files: 0, objects: 0 } as const
  }
  const limits = readAbandonedDraftLimits(process.env)
  if (!limits) return { status: 'unavailable', files: 0, objects: 0 } as const
  const budget = AbortSignal.timeout(limits.durationMs)
  const admin = createAdminClient((input, init) => fetch(input, {
    ...init,
    signal: AbortSignal.any([budget, AbortSignal.timeout(5_000), ...(init?.signal ? [init.signal] : [])]),
  }))
  function rpc(name: string, args: Record<string, unknown>, signal: AbortSignal = budget) {
    return admin.rpc(name, args).abortSignal(AbortSignal.any([signal, budget, AbortSignal.timeout(5_000)]))
  }
  try {
    const coordinated = await rpc('coordinate_abandoned_draft_cleanup', {
      p_session_limit: limits.files,
      p_file_limit: limits.files,
    })
    const state = coordinated.error ? null : parseAbandonedDraftCoordination(coordinated.data)
    if (!state) return { status: 'unavailable', files: 0, objects: 0 } as const
    let reconciliation: ReturnType<typeof parseReconciliationObservation> = null
    let daily: Awaited<ReturnType<typeof discoverStorageBucket>> | null = null
    // Additive and independently opt-in. Reuse the existing coordinator and
    // scheduler; the database controls 24-hour starts and crash-safe cursors.
    // Service-authenticated flat listing reaches unknown nested catalogue keys;
    // the database owner retains its restricted RLS and no customer gains access.
    if (process.env.SWIFTPRESS_ABANDONED_DRAFT_DAILY_SCAN_ENABLED === 'true'
      && process.env.SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED === 'true') {
      try {
        const configured = await admin.storage.getBucket('order-files')
        if (configured.error || configured.data?.id !== 'order-files' || configured.data.public !== false) {
          throw new Error('Managed private bucket unavailable')
        }
        const bucket = admin.storage.from('order-files')
        daily = await discoverStorageBucket({
          async claim() {
            const result = await rpc('claim_abandoned_storage_scan', {})
            if (result.error) throw new Error('Storage discovery lease unavailable')
            return result.data
          },
          list: options => bucket.listV2(options, { signal: budget }),
          info: path => bucket.info(path),
          async commit(lease, objects, next, upper) {
            const result = await rpc('commit_abandoned_storage_page', {
              p_run: lease.run_id, p_lease: lease.lease_id, p_cursor: lease.cursor,
              p_next: next, p_upper: upper, p_objects: objects,
            })
            return !result.error && result.data === true
          },
          async fail(lease) {
            if (budget.aborted) return // lease expires; the cursor is unchanged
            await rpc('fail_abandoned_storage_page', { p_run: lease.run_id, p_lease: lease.lease_id })
          },
        }, budget)
      } catch {
        // This records uncertainty/backoff; never repeats the failed page here.
        // If the overall budget expired, do not issue another request.
        return { status: 'unavailable', files: 0, objects: 0 } as const
      }
    }
    // Reuse this short-lived coordinator, with no additional scheduler or
    // Storage requests. Disabled unless maintenance was explicitly enabled.
    // An absent additive contract fails closed; never substitute cleanup RPCs.
    if (process.env.SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED === 'true') {
      const result = await rpc('observe_abandoned_draft_reconciliation', { p_limit: limits.files })
      reconciliation = result.error ? null : parseReconciliationObservation(result.data)
      if (!reconciliation) {
        return { status: 'unavailable', files: 0, objects: 0 } as const
      }
    }
    // Explicitly opt-in operational policy. It cannot call the legacy finalizer
    // and still needs database eligibility/deletion authority. Disabled by default.
    if (deletionEnabled && process.env.SWIFTPRESS_ABANDONED_DRAFT_EVENTUAL_CLEANUP_ENABLED === 'true') {
      const bucket = admin.storage.from('order-files')
      // Independent bounded client for recording a result after caller timeout.
      // It has no remove capability here; it cannot retry the provider request.
      const recorder = createAdminClient((input, init) => fetch(input, { ...init, signal: AbortSignal.timeout(5_000) }))
      return await executeEventualCleanup({
        async claim() {
          const result = await rpc('claim_abandoned_eventual_cleanup', {})
          if (result.error) throw new Error('Operational claim unavailable')
          return result.data
        },
        info: path => bucket.info(path),
        async recheck(claim) {
          const result = await rpc('recheck_abandoned_eventual_cleanup', { p_execution: claim.execution_id, p_claim: claim.claim_id })
          return !result.error && result.data === true
        },
        async remove(path) {
          budget.throwIfAborted()
          const result = await bucket.remove([path])
          if (!result.error) return 'acknowledged'
          // Auth rejection has a terminal response before provider deletion;
          // other error responses may conceal partial/ambiguous backend work.
          const status = 'statusCode' in result.error ? String(result.error.statusCode) : ''
          return status === '401' || status === '403' ? 'rejected' : 'uncertain'
        },
        async observe(claim, outcome) {
          const result = await recorder.rpc('observe_abandoned_eventual_cleanup', {
            p_execution: claim.execution_id, p_claim: claim.claim_id, p_outcome: outcome,
          })
          return !result.error && result.data === true
        },
      }, budget)
    }
    if (!state.ready || !deletionEnabled) {
      return { status: 'idle', files: 0, objects: 0, ...(reconciliation ? { reconciliation } : {}), ...(daily ? { daily } : {}) } as const
    }
    const port: AbandonedDraftCleanupPort = {
      // This legacy permanent-finality entry point remains unavailable.
      // Daily observations do not implement the new eventual-removal authority;
      // flags, RPC fields or metadata 404s cannot bypass this legacy guard.
      async verificationAvailable() { return false },
      async claim(_mode, signal) {
        const result = await rpc('claim_abandoned_draft_file_cleanup', {
          p_file_limit: limits.files, p_object_limit: limits.objects,
          p_max_attempts: ABANDONED_DRAFT_LIMITS.attempts,
        }, signal)
        return result.error ? null : parseAbandonedDraftBatch(result.data, limits)
      },
      async recheck(batch, signal) {
        const result = await rpc('recheck_abandoned_draft_file_cleanup', { p_execution_id: batch.execution_id }, signal)
        return result.error ? null : parseAbandonedDraftBatch(result.data, limits)
      },
      async remove(paths, signal) {
        signal.throwIfAborted()
        budget.throwIfAborted()
        const result = await admin.storage.from('order-files').remove(paths)
        signal.throwIfAborted()
        budget.throwIfAborted()
        return !result.error
      },
      async absent(path, signal) {
        signal.throwIfAborted()
        budget.throwIfAborted()
        const result = await admin.storage.from('order-files').info(path)
        signal.throwIfAborted()
        budget.throwIfAborted()
        // info() may fail at the catalog lookup before reaching the backend.
        // Keep the probe diagnostic-only; it supplies no physical proof.
        void result
        return false
      },
      async finalize(batch, signal) {
        const result = await rpc('finalize_abandoned_draft_file_cleanup', { p_execution_id: batch.execution_id }, signal)
        return !result.error && result.data === true
      },
      async retry(batch, signal) {
        const result = await rpc('retry_abandoned_draft_file_cleanup', { p_execution_id: batch.execution_id }, signal)
        if (result.error || result.data !== true) throw new Error('Abandoned draft retry registration unavailable')
      },
    }
    return await executeAbandonedDraftCleanup(port, limits)
  } catch {
    return { status: 'unavailable', files: 0, objects: 0 } as const
  }
}
