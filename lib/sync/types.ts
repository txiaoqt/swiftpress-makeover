/** Retrieve authoritative data for the consumer's current authorization scope.
 * Cancellation is cooperative: check signal.aborted immediately before publishing
 * any asynchronous result, including after each awaited operation.
 */
export type SyncRefresh = (signal: AbortSignal) => void | Promise<void>

/** Required consumer error handling; it must not expose private error details. */
export type SyncRefreshErrorHandler = (error: unknown) => void | Promise<void>
