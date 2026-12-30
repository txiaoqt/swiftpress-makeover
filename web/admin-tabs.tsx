'use client'

import type { ReactNode } from 'react'
import { createContext, useContext, useLayoutEffect, useState } from 'react'
import { cache } from './nav'

const AdminScope = createContext<string | null>(null)

// Mounted inside the verified layout, above the route-specific broadcast boundary.
// The layout keys this provider by account and (for staff) assigned branch.
export function AdminTabs({ children }: { children: ReactNode }) {
  const [scope] = useState(() => crypto.randomUUID())
  useLayoutEffect(() => () => {
    cache.removeQueries({ queryKey: ['admin', 'tab', scope] })
  }, [scope])
  return <AdminScope.Provider value={scope}>{children}</AdminScope.Provider>
}

export function useAdminTab(pattern: string | undefined, search: string) {
  const scope = useContext(AdminScope)
  if (!scope || search || !pattern || pattern.includes(':')) return null
  // Never replay a draft, scanner, printable document, or action result.
  if (!/^\/(staff|super-admin)(\/(account|orders|branches|staff|reports|configuration|inventory|inventory\/transfers|inventory-transactions|job-batches|release-records|standard-operations|tarpaulin|bw-print|colored-print|photo-print|book-binding|notifications))?$/.test(pattern)) return null
  return scope
}
