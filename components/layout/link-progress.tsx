'use client'

import { useLinkStatus } from '@/web/link'

export function LinkProgress() {
  const { pending } = useLinkStatus()
  if (!pending) return null
  return (
    <span role="status" className="pointer-events-none fixed inset-x-0 top-0 z-[100] h-1 bg-blue-200">
      <span className="block h-full w-2/3 bg-blue-600 motion-safe:animate-pulse" />
      <span className="sr-only">Loading…</span>
    </span>
  )
}
