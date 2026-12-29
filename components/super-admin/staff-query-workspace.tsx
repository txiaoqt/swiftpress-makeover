'use client'

import { useQuery } from '@tanstack/react-query'
import { useContext, useEffect, useRef } from 'react'
import AdminLoading from '../layout/admin-loading'
import { AdminScope, directoryQuery } from './admin-query-provider'
import { StaffManagementWorkspace } from './staff-management'
import { BranchManagementWorkspace } from './branch-management'

export function DirectoryWorkspace({ profileId, revision, directory }: {
  profileId: string; revision: string; directory: 'staff' | 'branches'
}) {
  const scope = useContext(AdminScope)
  const matches = scope?.profileId === profileId
  const query = useQuery({ ...directoryQuery(profileId, directory), enabled: matches })
  // Server actions revalidate this route. Refresh the rows without remounting
  // the forms or moving private action results into the query cache.
  const previous = useRef(revision)
  const { refetch } = query
  useEffect(() => {
    if (matches && previous.current !== revision) void refetch()
    previous.current = revision
  }, [matches, revision, refetch])

  if (!matches) return <main className="p-8">Your session changed. Reload to continue.</main>
  if (query.isError) {
    return (
      <main className="p-8">
        <h1 className="text-2xl font-bold">{directory === 'staff' ? 'Staff Management' : 'Branch Management'}</h1>
        <p role="alert" className="my-4">Unable to load {directory}. Check your session and try again.</p>
        <button type="button" className="underline" onClick={() => void query.refetch()}>Try again</button>
      </main>
    )
  }
  if (query.isPending) return <AdminLoading />
  if (!('staff' in query.data)) return <BranchManagementWorkspace shopName={scope.shopName} management={query.data} />
  return <StaffManagementWorkspace shopName={scope.shopName} management={query.data} />
}
