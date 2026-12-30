import { useLocation, useSearchParams as useParams } from 'react-router-dom'
import { QueryClient } from '@tanstack/react-query'
import loaders from 'virtual:actions'
import { earlyUpload } from './early-upload.mjs'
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
  earlyUpload,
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
  const res = await fetch(path, {
    method: 'POST',
    headers: { 'X-SwiftPress': '1', ...headers },
    body,
    signal,
    redirect: 'error',
  })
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
export function action(name) {
  if (Object.hasOwn(loaders, name)) {
    return async (...args) => {
      const attempt = name === 'createRegisteredCustomerDraftAction' && earlyUpload.get()
      try {
        const run = await loaders[name]()
        return await run(...args)
      } catch (error) {
        if (!(error instanceof Navigation) || !error.url) throw error
        if (name === 'createRegisteredCustomerDraftAction' &&
            /^\/order\/draft\/[a-f0-9-]{36}$/i.test(error.url)) {
          const shopName = cache.getQueryData(['customer', 'workspace-navigation'])?.shopName
          if (location.pathname === '/order/new' && (!attempt || earlyUpload.bind(attempt.token, error.url))) {
            router.navigate(error.url, { replace: true, state: { shopName } })
          }
          return args[0]
        }
        location.replace(error.url)
        return new Promise(() => {})
      } finally {
        if (attempt && earlyUpload.get()?.token === attempt.token &&
            earlyUpload.get()?.path === '/order/new') earlyUpload.clear()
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
