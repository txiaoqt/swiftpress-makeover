/** A late protected-read response cannot update a disposed account, branch, or route view. */
export async function publishProtectedRead<T>(
  signal: AbortSignal,
  read: () => Promise<T>,
  publish: (value: T) => void,
): Promise<void> {
  if (signal.aborted) return
  const value = await read()
  if (!signal.aborted) publish(value)
}
