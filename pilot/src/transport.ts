import { QueryClient } from '@tanstack/react-query'
import type { BranchManagement } from '@/lib/super-admin/branch-management'

export type Shell = { profileId: string; shopName: string; branches: BranchManagement }
export const client = new QueryClient({
  defaultOptions: { queries: { retry: false, staleTime: 5_000, gcTime: 30_000 } },
})
let profile: string | undefined

export function leave(path: '/login' | '/auth/session') {
  profile = undefined
  client.clear()
  document.getElementById('root')?.setAttribute('hidden', '')
  window.location.replace(path)
}

export async function request<T>(query: string, body?: FormData, signal?: AbortSignal): Promise<T> {
  const bootstrap = query === 'view=shell'
  const expected = profile
  if (!bootstrap && !expected) throw new Error('Missing session')
  const response = await fetch('/api/super-admin/pilot?' + query, {
    headers: { 'x-swiftpress-pilot': '1', 'x-staff-profile': expected ?? '' },
    method: body ? 'POST' : 'GET', body, signal, cache: 'no-store', redirect: 'manual',
  })
  if (response.type === 'opaqueredirect' || [401, 403].includes(response.status)) {
    leave('/auth/session')
    throw new Error('Session changed')
  }
  if (!response.ok || !response.headers.get('content-type')?.includes('application/json')) {
    throw new Error('The requested operation could not be verified.')
  }
  const result: T = await response.json()
  if (expected !== profile) throw new Error('Session changed')
  return result
}

export async function loadShell(signal: AbortSignal) {
  const shell = await request<Shell>('view=shell', undefined, signal)
  const { profileId } = shell
  if (signal.aborted || !profileId || (profile && profile !== profileId)) {
    if (!signal.aborted) leave('/auth/session')
    throw new Error('Session changed')
  }
  if (!profile) client.setQueryData(['super_admin', profileId, 'branches'], shell.branches)
  profile = profileId
  return shell
}

export function refresh() {
  void client.invalidateQueries()
}
