import { createElement, isValidElement } from 'react'
import { context, Navigation, requests } from './runtime.mjs'
import { providerTransport } from './provider.mjs'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { getSelectedBranchId } from '../../lib/auth/selected-branch'
import { getPublicShopBranding } from '../../lib/public/shop-branding'
import { normalizeRegisteredCustomerSubmissionId } from '../../lib/order/registered-customer-submission'
import { completeLogin } from './login-session.mjs'
import { getGuestSession } from '../../lib/auth/guest-session'
import { recoverAnchoredGuestOrder } from '../../lib/guest/anchored-order-recovery'

const origin = process.env.NEXT_PUBLIC_SITE_URL
const hosted = process.env.SWIFTPRESS_FUNCTION === '1'
if (hosted && (!origin || new URL(origin).origin !== origin || !origin.startsWith('https://'))) {
  throw Error('A secure application origin is required')
}
const development = process.env.SWIFTPRESS_DEV === '1'
const refs = new WeakMap()
function register(fn, id, args = []) {
  refs.set(fn, [id, args])
  Object.defineProperty(fn, 'bind', {
    value: (_, ...more) => register(Function.prototype.bind.call(fn, null, ...more), id, [...args, ...more]),
  })
  return fn
}
// Encode every object explicitly. User text and JSON cannot impersonate a component or action.
async function pack(input) {
  const value = await input
  if (value === undefined) return ['undefined']
  if (typeof value === 'function') {
    const ref = refs.get(value)
    if (!ref) throw Error('Unknown callback ' + value.name)
    return ['action', ref[0], await pack(ref[1])]
  }
  if (value === null || typeof value !== 'object') return value
  if (Array.isArray(value)) return ['list', ...await Promise.all(value.map(pack))]
  if (isValidElement(value)) {
    const { type, props, key } = value
    if (typeof type === 'symbol') return pack(props.children)
    if (typeof type === 'function' && !type.clientRef) return pack(type(props))
    if (typeof type !== 'string' && !type.clientRef) throw Error('Unsupported component')
    return [type.clientRef ? 'component' : 'html', type.clientRef || type, key, await pack(props)]
  }
  if (value instanceof Date) return ['date', value.toISOString()]
  if (Object.getPrototypeOf(value) !== Object.prototype && Object.getPrototypeOf(value) !== null) {
    throw Error('Unsupported props')
  }
  return ['object', ...await Promise.all(Object.entries(value).map(async ([key, v]) => [key, await pack(v)]))]
}

function match(table, path) {
  const parts = path.split('/')
  for (const [pattern, module] of table) {
    const names = pattern.split('/'), params = {}
    if (
      names.length === parts.length && names.every((item, i) => {
        if (!item.startsWith(':')) return item === parts[i]
        params[item.slice(1)] = decodeURIComponent(parts[i])
        return !!parts[i]
      })
    ) return { module, params, pattern }
  }
}
function argumentsFor(form) {
  return JSON.parse(form.get('args')).map(([kind, value]) => {
    if (kind === 'value') return value
    if (kind === 'file') return form.get(value)
    if (kind === 'form') {
      const data = new FormData()
      for (const [name, key] of value) data.append(name, form.get(key))
      return data
    }
    throw Error('Invalid argument')
  })
}
const mime = {
  js: 'text/javascript',
  mjs: 'text/javascript',
  html: 'text/html',
  css: 'text/css',
  svg: 'image/svg+xml',
  png: 'image/png',
  jpg: 'image/jpeg',
  webp: 'image/webp',
  ico: 'image/x-icon',
  woff2: 'font/woff2',
  pdf: 'application/pdf',
  json: 'application/json',
}
export function serve({ pages, layouts, api, actions, localIds, portal }) {
  const providerOrigin = new URL(Deno.env.get('NEXT_PUBLIC_SUPABASE_URL')).origin
  const transport = Symbol.for('swiftpress.providerTransport')
  if (!hosted && !globalThis[transport]) {
    globalThis.fetch = providerTransport(globalThis.fetch, providerOrigin)
    globalThis[transport] = true
  }
  for (const [id, fn] of Object.entries(actions)) register(fn, id)
  const files = new Set()
  const dist = 'web/dist/' + portal.role
  function scan(dir) {
    for (const file of Deno.readDirSync(dist + dir)) {
      const path = dir + '/' + file.name
      if (file.isDirectory) scan(path)
      if (file.isFile) files.add(path)
    }
  }
  if (!development && !hosted) scan('')
  async function dispatch(req, state) {
    const url = new URL(req.url), path = url.pathname.replace(/\/$/, '') || '/'
    const handler = match(api, path)
    if (handler) {
      if (
        !['GET', 'HEAD'].includes(req.method) && req.headers.has('origin') &&
        req.headers.get('origin') !== origin
      ) return new Response(null, { status: 403 })
      req.cookies = state.jar
      const fn = Object.hasOwn(handler.module, req.method) && handler.module[req.method]
      return fn ? fn(req, { params: Promise.resolve(handler.params) }) : new Response(null, { status: 405 })
    }
    let page = match(pages, path)
    if (req.method === 'GET' || req.method === 'HEAD') {
      if (hosted || development) return new Response(null, { status: 404 })
      const asset = files.has(url.pathname) ? url.pathname : page ? '/index.html' : null
      if (!asset) return new Response('Page not found', { status: 404 })
      return new Response(req.method === 'HEAD' ? null : await Deno.readFile(dist + asset), {
        headers: {
          'Content-Type': mime[asset.split('.').pop()] || 'application/octet-stream',
          'Cache-Control': asset.startsWith('/assets/') ? 'public,max-age=31536000,immutable' : 'no-cache',
        },
      })
    }
    if (
      !page || req.method !== 'POST' || req.headers.get('origin') !== origin ||
      req.headers.get('x-swiftpress') !== '1'
    ) return new Response(null, { status: 403 })
    if (path === '/login' && req.headers.get('x-login-session') === '1' && !req.headers.has('x-action')) {
      if (req.headers.get('content-type')?.split(';')[0] !== 'application/json') {
        return new Response(null, { status: 415 })
      }
      return completeLogin(req, portal.role)
    }
    if (path === '/' && req.headers.get('x-session-context') === '1') {
      const id = state.jar.get('swiftpress_selected_branch')?.value
      return Response.json({
        recovery: Boolean(state.jar.get('swiftpress_password_recovery')?.value),
        branch: id && /^[a-f0-9-]{36}$/i.test(id) ? id : null,
      })
    }
    const action = req.headers.get('x-action')
    if (action) {
      if (!Object.hasOwn(actions, action) || localIds.includes(action)) {
        return new Response(null, { status: 404 })
      }
      if (!req.headers.get('content-type')?.startsWith('multipart/form-data;')) {
        return new Response(null, { status: 415 })
      }
      let args
      try {
        args = argumentsFor(await req.formData())
      } catch {
        return new Response(null, { status: 400 })
      }
      const data = await actions[action](...args)
      return Response.json({ data, refresh: state.refresh })
    }
    // Only a verified, same-origin customer POST can create the first screen.
    // Never accept a draft snapshot or a branch override from the browser.
    let initial
    if (portal.role === 'customer' && path === '/order/new' && req.headers.has('x-start-order')) {
      const code = req.headers.get('x-start-order')
      if (!/^[a-z0-9_]{1,64}$/.test(code)) return new Response(null, { status: 400 })
      if (process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true' &&
          process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED !== 'true') {
        return new Response(null, { status: 503 })
      }
      const [{ supabase }, branch] = await Promise.all([
        requireRegisteredCustomer(), getSelectedBranchId(), getPublicShopBranding(),
      ])
      if (!branch) return Response.json({ redirect: '/branch-selection' })
      const { data, error } = await supabase.rpc('initialize_customer_draft', {
        p_branch_id: branch, p_service_code: code,
        p_lifecycle: process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED === 'true',
      })
      if (error?.code === 'PGRST202') return Response.json({ legacy: true })
      if (error?.code === '42501') return Response.json({ redirect: '/auth/error' })
      if (error || !normalizeRegisteredCustomerSubmissionId(data?.id) ||
          data.upload?.branch_id !== branch || data.upload?.service_code !== code) {
        return Response.json({ unavailable: true })
      }
      initial = data
      page = match(pages, '/order/draft/' + data.id)
    }
    if (!page.module) return new Response(null, { status: 405 })
    const query = Object.create(null)
    for (const [key, val] of url.searchParams) query[key] = key in query ? [].concat(query[key], val) : val
    const props = { params: Promise.resolve(page.params), searchParams: Promise.resolve(query) }
    if (initial) props.initial = initial
    let tree = createElement(page.module, props)
    for (const [prefix, layout] of layouts) {
      if (!(page.pattern === prefix || page.pattern.startsWith(prefix + '/'))) continue
      tree = createElement(layout, props, tree)
    }
    let guest
    if (path.startsWith('/guest/')) {
      const session = await getGuestSession()
      const order = session?.status === 'anchored' ? await recoverAnchoredGuestOrder(session) : null
      guest = { canChooseService: session?.status === 'open', orderId: order?.orderId ?? null }
    }
    if (initial) {
      const draft = '/order/draft/' + initial.id
      try {
        return Response.json({ draft, tree: await pack(tree) })
      } catch (error) {
        // Creation committed. Retry only the existing draft read, never its write.
        if (error instanceof Navigation) throw error
        console.error('Initial order render failed', error.name)
        return Response.json({ draft })
      }
    }
    return Response.json({ tree: await pack(tree), guest })
  }
  async function handle(req) {
    if (hosted) {
      const incoming = new URL(req.url)
      const prefix = new RegExp('^/(?:functions/v1/)?' + portal.functionName + '(?=/|$)')
      if (!prefix.test(incoming.pathname)) return new Response(null, { status: 404 })
      const dest = new URL(origin)
      dest.pathname = incoming.pathname.replace(prefix, '') || '/'
      dest.search = incoming.search
      req = new Request(dest, req)
    } else if (req.headers.get('host') !== new URL(origin).host) return new Response(null, { status: 403 })
    const state = context(req, portal.role)
    let response
    try {
      response = await requests.run(state, () => dispatch(req, state))
    } catch (e) {
      if (e instanceof Navigation && req.headers.get('x-swiftpress') !== '1') {
        response = new Response(null, { status: e.url ? 403 : 404 })
      } else if (e instanceof Navigation) {
        response = Response.json(e.url ? { redirect: e.url } : { missing: true })
      } else {
        console.error(e.name, e.stack?.split('\n').slice(1, 5).join('\n'))
        response = Response.json({ error: 'Request failed' }, { status: 500 })
      }
    }
    const headers = new Headers(response.headers)
    for (const cookie of state.headers.getSetCookie()) headers.append('Set-Cookie', cookie)
    if (!headers.has('cache-control')) headers.set('cache-control', 'private,no-store')
    headers.set('x-content-type-options', 'nosniff')
    return new Response(response.body, { status: response.status, headers })
  }
  if (hosted) Deno.serve(handle)
  else Deno.serve({ hostname: '127.0.0.1', port: development ? portal.worker : portal.preview }, handle)
}
