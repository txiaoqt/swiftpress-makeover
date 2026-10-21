import type { SyncRefresh, SyncRefreshErrorHandler } from './types'

/** Runs one refresh at a time and collapses requests made while it runs.
 * dispose() aborts the signal and drops queued work, but cannot undo published results.
 */
export class RefreshController {
  private readonly refresh: SyncRefresh
  private readonly onError: SyncRefreshErrorHandler
  private active = false
  private disposed = false
  private trailing = false
  private abortController = new AbortController()
  private trailingWaiters: Array<() => void> = []
  private currentWaiters: Array<() => void> = []

  constructor(refresh: SyncRefresh, onError: SyncRefreshErrorHandler) {
    this.refresh = refresh
    this.onError = onError
  }

  request(): Promise<void> {
    if (this.disposed) return Promise.resolve()
    if (this.active) {
      this.trailing = true
      return new Promise((resolve) => { this.trailingWaiters.push(resolve) })
    }
    this.active = true
    return this.run()
  }

  dispose(): void {
    if (this.disposed) return
    this.disposed = true
    this.trailing = false
    this.abortController.abort()
    this.resolveTrailingWaiters()
    this.resolveCurrentWaiters()
  }

  private resolveTrailingWaiters(): void {
    for (const resolve of this.trailingWaiters.splice(0)) resolve()
  }

  private resolveCurrentWaiters(): void {
    for (const resolve of this.currentWaiters.splice(0)) resolve()
  }

  private async run(): Promise<void> {
    try {
      do {
        this.trailing = false
        this.currentWaiters = this.trailingWaiters.splice(0)
        try {
          await this.refresh(this.abortController.signal)
        } catch (error) {
          if (!this.disposed) {
            try { await this.onError(error) } catch { /* Error reporting cannot strand the queue. */ }
          }
        }
        this.resolveCurrentWaiters()
      } while (!this.disposed && this.trailing)
    } finally {
      this.active = false
      this.resolveTrailingWaiters()
      this.resolveCurrentWaiters()
    }
  }
}
