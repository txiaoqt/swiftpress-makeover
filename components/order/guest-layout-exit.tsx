'use client'
import type { ReactNode } from 'react'
import { usePathname } from 'next/navigation'
/** Setup owns its action placement; other draft routes retain the layout exit. */
export function GuestLayoutExit({children}:{children:ReactNode}) {
  const path=usePathname()
  return /^\/guest\/order\/draft\/[^/]+\/?$/.test(path)?null:children
}
