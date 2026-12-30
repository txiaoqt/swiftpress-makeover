'use client'

import { QueryClient, QueryClientProvider, queryOptions } from '@tanstack/react-query'
import { createContext, useState, type ReactNode, type SyntheticEvent } from 'react'
import type { StaffManagement } from '@/lib/super-admin/staff-management'
import type { BranchManagement } from '@/lib/super-admin/branch-management'

type Scope = { profileId: string; shopName: string }
export const AdminScope = createContext<Scope | null>(null)

type Directory = { staff: StaffManagement; branches: BranchManagement }
type BranchReader = (profileId: string) => Promise<BranchManagement | null>
let branchReader: BranchReader | undefined
class TemporaryDirectoryError extends Error {}
export function configureBrowserBranchSource(reader: BranchReader) {
  branchReader = reader
}
export function directoryQuery<K extends keyof Directory>(profileId: string, directory: K) {
  return queryOptions({
    queryKey: ['super_admin', profileId, directory] as const,
    gcTime: 60_000,
    staleTime: 5_000,
    retry: (failures, error) => failures === 0 && error instanceof TemporaryDirectoryError,
    retryDelay: 250,
    queryFn: async ({ signal }): Promise<Directory[K]> => {
      if (directory === 'branches' && branchReader) {
        const branches = await branchReader(profileId)
        if (!branches || signal.aborted) throw new Error('Directory unavailable')
        return branches as Directory[K]
      }
      const response = await fetch('/api/super-admin/' + directory, {
        headers: { 'x-staff-profile': profileId },
        cache: 'no-store', redirect: 'error', signal,
      }).catch(error => {
        if (signal.aborted || !(error instanceof TypeError)) throw error
        throw new TemporaryDirectoryError('Directory connection failed')
      })
      if (response.status >= 500) throw new TemporaryDirectoryError('Directory unavailable')
      if (!response.ok) throw new Error('Directory unavailable')
      return response.json()
    },
  })
}

export function AdminQueryProvider({ children, profileId, shopName }: Scope & { children: ReactNode }) {
  // The layout keys this provider by verified profile. No shared or persisted cache.
  const [client] = useState(() => new QueryClient({ defaultOptions: { queries: { gcTime: 30_000 } } }))
  function discardInactiveLists() {
    client.removeQueries({ queryKey: ['super_admin', profileId], type: 'inactive' })
    client.removeQueries({ queryKey: ['screen', 'super_admin', profileId] })
  }

  function prefetch(event: SyntheticEvent) {
    if (!(event.target instanceof Element)) return
    const path = event.target.closest('a')?.getAttribute('href')
    if (path === location.pathname) return
    if (path === '/super-admin/staff' || path === '/super-admin/branches') {
      void client.prefetchQuery(directoryQuery(profileId, path === '/super-admin/staff' ? 'staff' : 'branches'))
    }
  }

  return (
    <QueryClientProvider client={client}>
      <AdminScope.Provider value={{ profileId, shopName }}>
        <div className="contents" onPointerOver={prefetch} onFocus={prefetch}
          onPointerDown={prefetch} onSubmitCapture={discardInactiveLists}>
          {children}
        </div>
      </AdminScope.Provider>
    </QueryClientProvider>
  )
}
