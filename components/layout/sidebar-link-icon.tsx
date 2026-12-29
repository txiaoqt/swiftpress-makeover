'use client'

import { useLinkStatus } from '@/web/link'

// The link goes pending before the server can stream the destination's loading UI.
export function SidebarLinkIcon({ children }: { children: React.ReactNode }) {
  const { pending } = useLinkStatus()
  if (!pending) return children
  return (
    <span role="status" className="grid size-5 shrink-0 place-items-center">
      <span className="sr-only">Loading…</span>
      <span aria-hidden="true" className="size-4 rounded-full border-2 border-teal-700 border-t-transparent motion-safe:animate-spin" />
    </span>
  )
}
