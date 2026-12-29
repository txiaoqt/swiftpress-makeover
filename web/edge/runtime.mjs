import { AsyncLocalStorage } from 'node:async_hooks'
import { parseCookie, stringifySetCookie } from 'cookie'

export const requests = new AsyncLocalStorage()
export function requireRequest() {
  if (!requests.getStore()) throw Error('Missing request context')
}
export function cache(fn) {
  return (...args) => {
    const { memo } = requests.getStore()
    if (!memo.has(fn)) memo.set(fn, new Map())
    const entries = memo.get(fn)
    const key = JSON.stringify(args)
    if (!entries.has(key)) entries.set(key, fn(...args))
    return entries.get(key)
  }
}
export const cookies = async () => requests.getStore().jar
export const revalidatePath = () => {
  requests.getStore().refresh = true
}
export class Navigation extends Error {}
export function redirect(url) {
  throw Object.assign(new Navigation(), { url })
}
export function notFound() {
  throw new Navigation()
}
export function rethrowNavigation(e) {
  if (e instanceof Navigation) throw e
}
function set(headers, name, value, options) {
  const cookie = typeof name === 'string' ? { name, value, ...options } : name
  const store = requests.getStore()
  headers.append('Set-Cookie', stringifySetCookie({
    path: '/',
    ...cookie,
    name: store.cookieName(cookie.name),
    domain: undefined,
  }))
}
export class PortalResponse extends Response {
  static json(data, opts) {
    const response = Response.json(data, opts)
    return new PortalResponse(response.body, response)
  }
  static redirect(url, opts = 307) {
    const response = new PortalResponse(null, typeof opts === 'number' ? { status: opts } : opts)
    response.headers.set('Location', String(url))
    return response
  }
  cookies = { set: (...args) => set(this.headers, ...args) }
}
export function context(req, role) {
  const headers = new Headers()
  const auth = 'swiftpress-' + role + '-auth'
  const statePrefix = 'swiftpress-' + role + '-state-'
  const authCookie = (name) => name === auth || name.startsWith(auth + '.') ||
    name === auth + '-code-verifier' || name.startsWith(auth + '-code-verifier.')
  const cookieName = (name) => authCookie(name) ? name : statePrefix + name
  const values = Object.create(null)
  for (const [name, value] of Object.entries(parseCookie(req.headers.get('cookie') || ''))) {
    if (authCookie(name)) values[name] = value
    else if (name.startsWith(statePrefix)) values[name.slice(statePrefix.length)] = value
  }
  const jar = {
    getAll: () => Object.entries(values).map(([name, value]) => ({ name, value })),
    get: (name) => Object.hasOwn(values, name) ? { name, value: values[name] } : undefined,
    set(name, value, options) {
      set(headers, name, value, options)
      if (typeof name === 'string') values[name] = value
      else values[name.name] = name.value
    },
    delete(name) {
      jar.set(name, '', { maxAge: 0 })
      delete values[name]
    },
  }
  return { headers, jar, cookieName, refresh: false, memo: new Map() }
}
