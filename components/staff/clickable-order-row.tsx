'use client'

import { useRouter } from 'next/navigation'
import type { KeyboardEvent, ReactNode } from 'react'

export function ClickableOrderRow({
  accessibleLabel,
  children,
  href,
}: {
  accessibleLabel: string
  children: ReactNode
  href: string
}) {
  const router = useRouter()
  const navigate = () => router.push(href)

  function handleKeyDown(event: KeyboardEvent<HTMLTableRowElement>) {
    if (event.key !== 'Enter') return
    event.preventDefault()
    navigate()
  }

  return <tr
    role="link"
    tabIndex={0}
    aria-label={accessibleLabel}
    onClick={navigate}
    onKeyDown={handleKeyDown}
    className="cursor-pointer transition-colors hover:bg-blue-50/60 focus-visible:bg-blue-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-blue-600"
  >
    {children}
  </tr>
}
