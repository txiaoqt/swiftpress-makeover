import { createElement, lazy, Suspense, useLayoutEffect } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter, matchPath, Outlet, Route, Routes, useLocation, useNavigate } from 'react-router-dom'
import { QueryClientProvider, useQuery } from '@tanstack/react-query'
import { SessionChangeBoundary } from '@/components/session-change-boundary'
import { ScreenCache } from '@/components/layout/screen-preview'
import { render, withSiblingKey } from './direct'
import { prepareDraftComponents } from './draft-components.mjs'
import { clients, CustomerWorkspace, direct, GuestLayout, paths } from 'virtual:registry'
import { action, cache, request, router } from './nav'
import Link from './link'
import Image from './image'
import Form from './form'
import './styles.css'
import AdminLoading from '@/components/layout/admin-loading'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { customerWorkspaceRoutes } from '@/lib/presentation/customer-navigation'
import { CustomerPageLoading } from './customer-page-loading'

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
  const { pathname } = useLocation()
  if (process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer') {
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
  const query = useQuery({
    queryKey: [shell ? 'shell' : 'page', path],
    queryFn: async ({ signal }) => {
      const load = direct[shell ? shell + '/layout' : pattern]
      if (load) return render(load, search, matchPath(pattern || '/*', pathname)?.params || {}, pattern, signal)
      const guest = GuestLayout && pathname.startsWith('/guest/')
      const [view, branding] = await Promise.all([
        request(path, {}, undefined, signal),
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
  return <Suspense fallback={<Loading />}>{query.isPending ? <Loading /> : <>
    {query.data}
    {!shell && <FragmentTarget key={path} />}
  </>}</Suspense>
}
function App() {
  const location = useLocation()
  const navigate = useNavigate()
  useLayoutEffect(() => {
    router.navigate = navigate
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
function clearCustomerQueries() {
  const customerQueries = { queryKey: ['customer'] }
  void cache.cancelQueries(customerQueries)
  cache.removeQueries(customerQueries)
}
createRoot(document.getElementById('root')).render(
  <BrowserRouter future={{ v7_startTransition: true, v7_relativeSplatPath: true }}>
    <QueryClientProvider client={cache}>
      <SessionChangeBoundary onIdentityChange={process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer' ? clearCustomerQueries : undefined}>
        <ScreenCache>
          <App />
        </ScreenCache>
      </SessionChangeBoundary>
    </QueryClientProvider>
  </BrowserRouter>,
)
