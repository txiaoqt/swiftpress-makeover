import { useLocation, useSearchParams as useParams } from 'react-router-dom'
import { QueryClient } from '@tanstack/react-query'
import loaders from 'virtual:actions'
import { draftTransport } from './draft-region.mjs'

const send = draftTransport(process.env.NEXT_PUBLIC_SUPABASE_URL, (path, options) => fetch(path, options))
let scheduled = false
/** @param {string} path @param {'page'|'layout'} [scope] */
export function revalidatePath(path, scope) {
  if (scheduled) return
  scheduled = true
  queueMicrotask(() => {
    scheduled = false
    void router.refresh()
  })
}
export const cache = new QueryClient({
  defaultOptions: {
    queries: {
      retry: false,
      refetchOnWindowFocus: false,
      refetchOnReconnect: false,
      structuralSharing: false,
      gcTime: 0,
    },
  },
})
export const router = {
  refresh: () => {
    cache.removeQueries({ queryKey: ['admin', 'tab'], type: 'inactive' })
    return cache.invalidateQueries()
  },
  refreshPage: () => cache.invalidateQueries({
    predicate: ({ queryKey: key }) => {
      const path = location.pathname + location.search
      return (key[0] === 'page' && key[1] === path) ||
        ((key[0] === 'customer' || key[0] === 'admin') && key[1] === 'tab' && key[3] === path)
    },
  }),
  push: (url) => router.navigate(url),
  replace: (url) => router.navigate(url, { replace: true }),
  back: () => history.back(),
  forward: () => history.forward(),
  prefetch: () => {},
}
export function useRouter() {
  return router
}
export function usePathname() {
  return useLocation().pathname
}
export function useSearchParams() {
  return useParams()[0]
}
export function rethrowNavigation(error) {
  if (error instanceof Navigation || error?.name === 'AbortError') throw error
}
export async function request(path, headers, body, signal) {
  const res = await send(path, {
    method: 'POST',
    headers: { 'X-SwiftPress': '1', ...headers },
    body,
    signal,
    redirect: 'error',
  }, location.pathname)
  if (!res.ok) throw Error('SwiftPress could not complete this request.')
  const result = await res.json()
  signal?.throwIfAborted()
  if (result.redirect) {
    const url = new URL(result.redirect, location.href)
    if (!['https:', 'http:'].includes(url.protocol)) throw Error('Invalid destination')
    location.replace(url)
    return new Promise(() => {})
  }
  return result
}
// Hand off the server-rendered tree once, without putting customer data in
// history, persisted storage or the cache of a subsequent draft visit.
let opening
export function clearDraftOpening(destination) {
  if (!destination || opening?.draft !== destination) opening = undefined
}
export function takeDraftScreen(path) {
  if (opening?.draft !== path) return
  const tree = opening.tree
  clearDraftOpening()
  return tree
}
async function startDraft(form) {
  const codes = form.getAll('serviceCode')
  if (codes.length !== 1 || typeof codes[0] !== 'string' || !/^[a-z0-9_]{1,64}$/.test(codes[0])) {
    return { status: 'error', message: 'Select an available SwiftPress service.' }
  }
  const attempt = {}
  opening = attempt
  let result
  try {
    result = await request('/order/new', { 'X-Start-Order': codes[0] })
  } catch {
    result = null
  }
  if (opening !== attempt || location.pathname !== '/order/new') return { status: 'idle', message: '' }
  clearDraftOpening()
  if (result?.legacy) return null
  if (!/^\/order\/draft\/[a-f0-9-]{36}$/i.test(result?.draft)) {
    return { status: 'error', message: 'SwiftPress could not start the order. Check your branch and try again.' }
  }
  opening = result
  const shopName = cache.getQueryData(['customer', 'workspace-navigation'])?.shopName
  router.navigate(result.draft, { replace: true, state: { shopName } })
  return { status: 'idle', message: '' }
}

export function action(name) {
  if (Object.hasOwn(loaders, name)) {
    return async (...args) => {
      if (name === 'createRegisteredCustomerDraftAction') {
        const started = await startDraft(args[1])
        if (started) return started
      }
      const run = await loaders[name]()
      try {
        return await run(...args)
      } catch (error) {
        if (!(error instanceof Navigation) || !error.url) throw error
        if (name === 'createRegisteredCustomerDraftAction' &&
            /^\/order\/draft\/[a-f0-9-]{36}$/i.test(error.url)) {
          const shopName = cache.getQueryData(['customer', 'workspace-navigation'])?.shopName
          if (location.pathname === '/order/new') {
            router.navigate(error.url, { replace: true, state: { shopName } })
          }
          return args[0]
        }
        location.replace(error.url)
        return new Promise(() => {})
      }
    }
  }
  return async (...args) => {
    const form = new FormData()
    let counter = 0
    const add = (value) => {
      const key = String(++counter)
      form.append(key, value)
      return key
    }
    form.set(
      'args',
      JSON.stringify(args.map((arg) => {
        if (arg instanceof FormData) return ['form', Array.from(arg, ([k, v]) => [k, add(v)])]
        if (arg instanceof Blob) return ['file', add(arg)]
        return ['value', arg]
      })),
    )
    // Bound the cookie-only selection if the browser loses the worker response.
    // Changing an existing order has a separate database write. Never replay it.
    const selection = name === 'selectBranchAction' && args[1] instanceof FormData && !args[1].has('submissionId')
    const result = await request(location.pathname + location.search, { 'X-Action': name }, form,
      selection ? AbortSignal.timeout(12000) : undefined)
    if (result.refresh) void router.refresh()
    return result.data
  }
}
export class Navigation extends Error {}
/** @param {string} url @returns {never} */
export function redirect(url) {
  throw Object.assign(new Navigation(), { url })
}
/** @returns {never} */
export function notFound() {
  throw new Navigation()
}
