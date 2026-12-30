import { createElement, lazy, Suspense, useLayoutEffect } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter, matchPath, Outlet, useOutletContext, Route, Routes, useLocation, useNavigate } from 'react-router-dom'
import { QueryClientProvider, useQuery } from '@tanstack/react-query'
import { SessionChangeBoundary } from '@/components/session-change-boundary'
import { useAdminTab } from './admin-tabs.tsx'
import { ScreenCache } from '@/components/layout/screen-preview'
import { render, withSiblingKey } from './direct'
import { prepareDraftComponents } from './draft-components.mjs'
import { clients, CustomerWorkspace, direct, GuestLayout, paths } from 'virtual:registry'
import { action, cache, clearDraftOpening, request, router, takeDraftScreen } from './nav'
import Link from './link'
import Image from './image'
import Form from './form'
import './styles.css'
import AdminLoading from '@/components/layout/admin-loading'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { customerWorkspaceRoutes } from '@/lib/presentation/customer-navigation'
import { CustomerPageLoading } from './customer-page-loading'
import { OrderSetupLoading } from './order-setup-loading'

const workspaceRoutes = process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer'
  ? new Set(customerWorkspaceRoutes) : new Set()

if (process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer') {
  document.documentElement.dataset.swiftpressPortal = 'customer'
}

const components = new Map([['@/web/link#default', Link], ['@/web/image#default', Image], [
  '@/web/form#default',
  Form,
]])
function component(id) {
  if (!components.has(id)) {
    const [file, name] = id.split('#')
    components.set(id, lazy(async () => ({ default: (await clients[file]())[name] })))
  }
  return components.get(id)
}
function unpack(value) {
  if (!Array.isArray(value)) return value
  const [kind, id, key, props] = value
  switch (kind) {
    case 'undefined':
      return undefined
    case 'date':
      return new Date(id)
    case 'list':
      return value.slice(1).map((item, index) => withSiblingKey(unpack(item), index))
    case 'object':
      return Object.fromEntries(value.slice(1).map(([k, v]) => [k, unpack(v)]))
    case 'action':
      return action(id).bind(null, ...unpack(key))
    case 'component':
    case 'html': {
      const decoded = unpack(props)
      // React stringifies an explicit null key, giving every unkeyed sibling "null".
      if (key != null) decoded.key = key
      return createElement(kind === 'html' ? id : component(id), decoded)
    }
    default:
      throw Error('Invalid view')
  }
}
function Loading() {
  const { pathname, search, state } = useLocation()
  if (process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer') {
    if (matchPath('/order/draft/:submissionId', pathname)) return (
      <>
        <header className="border-b border-white/10 bg-[#123f5b]/95 text-white">
          <div className="mx-auto flex max-w-7xl items-center gap-2 px-4 py-2 sm:px-8 sm:py-3 lg:px-10">
            <img src="/branding/swiftpress-logo.png" alt="" className="size-9 rounded-md bg-white p-0.5 sm:size-10" />
            <span className="truncate text-lg font-bold tracking-tight sm:text-xl">
              {typeof state?.shopName === 'string' ? state.shopName : 'SwiftPress'}
            </span>
          </div>
        </header>
        <main className="min-h-screen bg-slate-50 px-4 pt-5 sm:px-8 sm:pt-10">
          <OrderSetupLoading />
        </main>
      </>
    )
    if (pathname === '/branch-selection' && !search) return (
      <div className="font-inter" aria-busy="true">
        <div className="h-[61px] border-b border-slate-200 bg-white sm:h-[73px]" />
        <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8 sm:py-12">
          <div className="mx-auto w-full max-w-2xl pt-14">
            <section className="rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-8">
              <h1 className="text-2xl font-bold tracking-tight text-slate-950 sm:text-3xl">Select a branch</h1>
              <p className="mt-2 max-w-xl text-sm leading-6 text-slate-600">Choose where your order will be processed. You can change branches before uploading your first file.</p>
              <div role="status" className="mt-6 rounded-lg bg-slate-50 p-5 text-sm text-slate-600">Loading available branches…</div>
            </section>
          </div>
        </main>
      </div>
    )
    const pattern = customerWorkspaceRoutes.find((route) => matchPath(route, pathname))
    if (pattern) return <CustomerPageLoading pattern={pattern} />
  }
  if (
    /^\/(super-admin|staff|dashboard|orders|branch-selection|order\/new|account|notifications)(\/|$)/.test(
      pathname,
    )
  ) return <AdminLoading />
  return (
    <main data-admin-loading='' aria-busy='true' className='p-8'>
      <div role='status' className='animate-pulse space-y-6'>
        <span className='sr-only'>Loading…</span>
        <div className='h-10 w-2/5 rounded-lg bg-slate-200' />
        <div className='h-36 rounded-xl bg-slate-100' />
      </div>
    </main>
  )
}
function FragmentTarget() {
  const { hash } = useLocation()
  useLayoutEffect(() => {
    if (!hash) return
    let id = hash.slice(1)
    try { id = decodeURIComponent(id) } catch { /* Use a literal fragment. */ }
    document.getElementById(id)?.scrollIntoView()
  }, [hash])
  return null
}
function Screen({ shell, pattern }) {
  const { pathname, search } = useLocation()
  const path = shell || pathname + search
  // Only the four fixed customer tabs share a short-lived display cache.
  // Drafts, order details and filtered URLs always use fresh screens.
  const workspace = useOutletContext()
  const adminScope = useAdminTab(pattern, search)
  const tab = workspace?.tabScope && !search &&
    ['/dashboard', '/orders', '/account', '/order/new'].includes(pattern)
  const queryKey = adminScope ? ['admin', 'tab', adminScope, path]
    : tab ? ['customer', 'tab', workspace.tabScope, path] : [shell ? 'shell' : 'page', path]
  const query = useQuery({
    queryKey,
    gcTime: tab || adminScope ? 60_000 : 0,
    staleTime: 0,
    // Only repeat read-only screens, never a form action or a draft initialization.
    retry: shell || adminScope || pattern === '/branch-selection' ? 1 : false,
    retryDelay: 200,
    queryFn: async ({ signal }) => {
      const load = direct[shell ? shell + '/layout' : pattern]
      if (load) {
        const refreshing = tab && cache.getQueryData(['customer', 'tab', workspace.tabScope, path]) != null
        return render(load, search, matchPath(pattern || '/*', pathname)?.params || {}, pattern, signal, refreshing)
      }
      const guest = GuestLayout && pathname.startsWith('/guest/')
      const firstTree = !shell && pattern === '/order/draft/:submissionId' && takeDraftScreen(path)
      const [view, branding] = await Promise.all([
        firstTree ? { tree: firstTree } : request(path, {}, undefined, signal),
        guest ? getPublicShopBranding() : null,
      ])
      if (guest && !view.missing) {
        const { canChooseService, orderId } = view.guest
        return (
          <GuestLayout
            shopName={branding.shop_name}
            canChooseService={canChooseService}
            recovery={orderId ? { orderId } : null}
          >
            {unpack(view.tree)}
          </GuestLayout>
        )
      }
      if (view.missing) return <main className='p-8'>Page not found.</main>
      if (!shell && matchPath('/order/draft/:submissionId', pathname)) {
        await prepareDraftComponents(view.tree, clients, components)
      }
      return unpack(view.tree)
    },
  }, cache)
  if (query.isError) {
    return (
      <main className='p-8' role='alert'>
        Unable to load this page. <button onClick={() => query.refetch()}>Retry</button>
      </main>
    )
  }
  // A returning admin can see the previous view immediately. Keep controls
  // inert until this visit's access checks and current data have resolved.
  const preview = adminScope && !query.isFetchedAfterMount && query.isFetching
  const content = adminScope
    ? <div className="contents" inert={preview || undefined} aria-busy={preview || undefined}>{query.data}</div>
    : query.data
  return <Suspense fallback={<Loading />}>{query.isPending ? <Loading /> : <>
    {content}
    {!shell && <FragmentTarget key={path} />}
  </>}</Suspense>
}
function App() {
  const location = useLocation()
  const navigate = useNavigate()
  useLayoutEffect(() => {
    if (location.pathname === '/order/new' && process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer') {
      // Only import UI code. A draft is created exclusively on service selection.
      for (const file of [
        'components/order/unified-order-workflow.tsx',
        'app/order/draft/[submissionId]/registered-customer-file-upload.tsx',
        'components/order/registered-draft-participation.tsx',
        'components/order/active-order-exit.tsx',
        'components/order/pending-document-preferences.tsx',
        'app/order/draft/[submissionId]/photo-print-setup.tsx',
      ]) void clients[file]?.().catch(() => {})
    }
    if (location.pathname === '/login' && process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer') {
      void direct['/branch-selection']?.().catch(() => {})
    }
  }, [location.pathname])
  useLayoutEffect(() => {
    router.navigate = navigate
    if (location.pathname !== '/order/new') clearDraftOpening(location.pathname)
    if (!location.hash) window.scrollTo(0, 0)
  }, [location, navigate])
  function submit(e) {
    const form = e.target
    if (e.defaultPrevented || form.method !== 'get' || form.target || typeof form.action !== 'string') return
    const url = new URL(form.action)
    if (url.origin !== window.location.origin || !paths.some((path) => matchPath(path, url.pathname))) return
    e.preventDefault()
    url.search = new URLSearchParams(new FormData(form, e.nativeEvent.submitter))
    navigate(url.pathname + url.search)
  }
  return (
    <div className='contents' onSubmit={submit}>
      <Routes>
        {workspaceRoutes.size > 0 && <Route element={<CustomerWorkspace />}>
          {paths.filter((p) => workspaceRoutes.has(p))
            .map((p) => <Route key={p} path={p} element={<Screen pattern={p} />} />)}
        </Route>}
        {['/super-admin', '/staff', ''].filter((shell) => !shell || paths.includes(shell)).map((shell) => (
          <Route key={shell} element={shell ? <Screen shell={shell} /> : <Outlet />}>
            {paths.filter((p) =>
              !workspaceRoutes.has(p) && (p.match(/^\/(super-admin|staff)(?=\/|$)/)?.[0] || '') === shell
            ).map((p) => <Route key={p} path={p} element={<Screen pattern={p} />} />)}
          </Route>
        ))}
        <Route path='*' element={<main>Page not found.</main>} />
      </Routes>
    </div>
  )
}
function clearPortalQueries() {
  clearDraftOpening()
  const portalQueries = { queryKey: [process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer' ? 'customer' : 'admin'] }
  void cache.cancelQueries(portalQueries)
  cache.removeQueries(portalQueries)
}
createRoot(document.getElementById('root')).render(
  <BrowserRouter future={{ v7_startTransition: true, v7_relativeSplatPath: true }}>
    <QueryClientProvider client={cache}>
      <SessionChangeBoundary onIdentityChange={clearPortalQueries}>
        <ScreenCache>
          <App />
        </ScreenCache>
      </SessionChangeBoundary>
    </QueryClientProvider>
  </BrowserRouter>,
)
