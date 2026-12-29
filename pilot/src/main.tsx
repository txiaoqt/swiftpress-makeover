import { createRoot } from 'react-dom/client'
import { useEffect, useMemo, type SyntheticEvent } from 'react'
import { BrowserRouter, Route, Routes, useLocation, useNavigate } from 'react-router-dom'
import { QueryClientProvider, queryOptions, useQuery } from '@tanstack/react-query'
import { SessionChangeBoundary } from '@/components/session-change-boundary'
import { B3BroadcastRoute } from '@/components/b3-broadcast-route'
import { SuperAdminShell } from '@/components/super-admin/super-admin-shell'
import { AdminScope, directoryQuery } from '@/components/super-admin/admin-query-provider'
import { DirectoryWorkspace } from '@/components/super-admin/staff-query-workspace'
import { DashboardView } from '@/components/super-admin/dashboard-view'
import AdminLoading from '@/components/layout/admin-loading'
import type { DashboardData } from '@/lib/super-admin/dashboard'
import { client, loadShell, request, type Shell } from './transport'
import { staffNotificationError, staffRefreshSnapshot, type StaffNotificationRefresh } from '@/lib/notifications/staff-refresh'
import { logout } from './actions'
import Link from './link'
import './styles.css'

function dashboardQuery(profileId: string, search: string) {
  return queryOptions({
    queryKey: ['super_admin', profileId, 'dashboard', search],
    queryFn: ({ signal }) => request<DashboardData | { invalid: string }>(
      'view=dashboard&' + search.slice(1), undefined, signal),
  })
}

function Unavailable({ retry }: { retry: () => void }) {
  return <main className="p-8">
    <p role="alert">Unable to load the current view. Check your connection and session.</p>
    <button className="mt-4 underline" onClick={retry}>Try again</button>
  </main>
}

function Dashboard({ profileId }: { profileId: string }) {
  const { search } = useLocation()
  const navigate = useNavigate()
  const query = useQuery(dashboardQuery(profileId, search))
  if (query.isPending) return <AdminLoading />
  if (query.isError) return <Unavailable retry={() => void query.refetch()} />
  if ('invalid' in query.data) return <main className="mx-auto max-w-3xl px-4 py-8 sm:px-8">
    <h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Dashboard</h1>
    <p role="alert" className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-red-800">{query.data.invalid}</p>
    <Link href="/super-admin" className="mt-4 inline-flex min-h-11 items-center rounded-lg bg-[#17365d] px-4 text-white">Return to dashboard</Link>
  </main>
  return <div className="contents" onSubmit={event => {
    const form = event.target
    if (!(form instanceof HTMLFormElement) || form.getAttribute('action') !== '/super-admin') return
    event.preventDefault()
    const params = new URLSearchParams()
    new FormData(form).forEach((value, key) => params.append(key, String(value)))
    form.closest('details')?.removeAttribute('open')
    navigate({ search: params.toString() })
  }}>
    <DashboardView {...query.data} />
  </div>
}

function Pilot() {
  const { pathname, search } = useLocation()
  const query = useQuery({
    queryKey: ['shell'], queryFn: ({ signal }) => loadShell(signal), staleTime: Infinity,
  })
  useEffect(() => {
    window.scrollTo({ top: 0, behavior: 'instant' })
    if (query.data) document.title = query.data.shopName + ' | Printing Made Easier'
  }, [pathname, search, query.data])
  if (query.isPending) return <AdminLoading />
  if (query.isError) return <Unavailable retry={() => void query.refetch()} />
  return <Workspace key={query.data.profileId} {...query.data} />
}

function Workspace({ shopName, profileId, branches }: Shell) {
  const { pathname, search } = useLocation()
  const feed = useQuery({
    queryKey: ['super_admin', profileId, 'notifications'],
    queryFn: ({ signal }) => request<StaffNotificationRefresh>('view=notifications', undefined, signal),
    refetchOnWindowFocus: false,
  })
  const notifications = useMemo(() => {
    const scope = { profileId, role: 'super_admin' as const, branchId: null }
    const snapshot = !feed.isError && feed.data ? staffRefreshSnapshot(scope, feed.data) : staffNotificationError
    return { scope, snapshot }
  }, [profileId, feed.data, feed.isError])
  function warm(event: SyntheticEvent) {
    const href = event.target instanceof Element && event.target.closest('a')?.getAttribute('href')
    if (href === pathname + search) return
    if (href === '/super-admin') void client.prefetchQuery(dashboardQuery(profileId, ''))
    if (href === '/super-admin/staff' || href === '/super-admin/branches') {
      void client.prefetchQuery(directoryQuery(profileId, href.endsWith('/staff') ? 'staff' : 'branches'))
    }
  }
  return (
    <AdminScope.Provider value={{ shopName, profileId }}>
      <div className="contents" onPointerOver={warm} onPointerDown={warm} onFocus={warm}>
        <SuperAdminShell shopName={shopName} displayName={branches.display_name} notifications={notifications} signOutAction={logout}>
          <B3BroadcastRoute accountId={profileId} role="super_admin" operationalOnly>
            <Routes>
              <Route path="/super-admin" element={<Dashboard profileId={profileId} />} />
              {(['branches', 'staff'] as const).map(directory =>
                <Route key={directory} path={'/super-admin/' + directory}
                  element={<DirectoryWorkspace key={directory} profileId={profileId} directory={directory} revision={profileId} />} />
              )}
            </Routes>
          </B3BroadcastRoute>
        </SuperAdminShell>
      </div>
    </AdminScope.Provider>
  )
}

createRoot(document.getElementById('root')!).render(
  <BrowserRouter future={{ v7_startTransition: true, v7_relativeSplatPath: true }}>
    <SessionChangeBoundary>
      <QueryClientProvider client={client}><Pilot /></QueryClientProvider>
    </SessionChangeBoundary>
  </BrowserRouter>,
)
