/** Retry only a confirmed rolled-back database call, never an unknown outcome. */
export async function openOrderSessionWithContentionRecovery<T extends {
  error: { code?: string } | null
}>(open: () => PromiseLike<T>): Promise<T> {
  const first = await open()
  if (!first.error || !['55P03', '57014'].includes(first.error.code ?? '')) return first
  await new Promise(resolve => setTimeout(resolve, 150))
  return await open()
}
