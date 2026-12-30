import { cloneElement, isValidElement, Suspense, use, useEffect } from 'react'
import { Outlet } from 'react-router-dom'
import { Navigation, router } from './nav'
import { openCustomerRead } from './customer-context.mjs'
import { customerWorkspaceRoutes } from '@/lib/presentation/customer-navigation'

export function withSiblingKey(child, index) {
  return isValidElement(child) && child.key == null
    ? cloneElement(child, { key: 'static:' + index })
    : child
}

function DeferredSection({ result }) {
  return use(result)
}

function SectionRedirect({ url }) {
  useEffect(() => location.replace(url), [url])
  return null
}

function sectionFailure(error, signal) {
  if (signal.aborted) return null
  if (error instanceof Navigation) {
    return error.url ? <SectionRedirect url={error.url} /> : <p>Page not found.</p>
  }
  return <div role="alert" className="px-5 py-3 text-sm text-slate-700">
    This section could not load. <button onClick={() => router.refresh()}>Retry</button>
  </div>
}

async function resolve(node, signal, defer) {
  signal.throwIfAborted()
  if (Array.isArray(node)) {
    // Resolving JSX creates a new list. Preserve explicit keys and key static siblings.
    const children = await Promise.all(node.map(child => resolve(child, signal, defer)))
    return children.map(withSiblingKey)
  }
  if (!isValidElement(node)) return node
  if (node.type?.constructor?.name === 'AsyncFunction') return resolve(await node.type(node.props), signal, defer)
  if (!node.props.children) return node
  if (defer && node.type === Suspense) {
    const section = resolve(node.props.children, signal).catch((error) => sectionFailure(error, signal))
    defer.push(section)
    return cloneElement(node, {}, <DeferredSection result={section} />)
  }
  return cloneElement(node, {}, await resolve(node.props.children, signal, defer))
}
export async function render(load, search, params, pattern, signal, refreshing = false) {
  const customer = /^\/(account|dashboard|branch-selection|notifications|orders|order)(\/|$)/.test(pattern ?? '')
  const close = customer ? openCustomerRead(signal) : undefined
  // These read-only pages await route authorization before returning their
  // layout. Their existing Suspense regions can then load independently.
  const sections = customerWorkspaceRoutes.includes(pattern) || pattern === '/branch-selection' ? [] : undefined
  const query = Object.create(null)
  for (const [key, val] of new URLSearchParams(search)) {
    query[key] = key in query ? [].concat(query[key], val) : val
  }
  try {
    const page = (await load()).default
    signal.throwIfAborted()
    const props = {
      params: Promise.resolve(params),
      searchParams: Promise.resolve(query),
      children: <Outlet />,
    }
    if (pattern?.startsWith('/order/draft/') && params.submissionId) {
      const layout = (await import('@/app/order/draft/[submissionId]/layout.tsx')).default
      signal.throwIfAborted()
      return await resolve(await layout({ ...props, children: <DraftPage page={page} inputs={props} /> }), signal)
    }
    const tree = await resolve(await page(props), signal, sections)
    // Resolve refreshed sections before replacing a visible tab.
    if (refreshing && sections?.length) await Promise.all(sections)
    signal.throwIfAborted()
    return tree
  } catch (e) {
    signal.throwIfAborted()
    if (!(e instanceof Navigation)) throw e
    if (!e.url) return <main>Page not found.</main>
    location.replace(e.url)
    return new Promise(() => {})
  } finally {
    if (sections?.length) void Promise.allSettled(sections).then(close)
    else close?.()
  }
}
async function DraftPage({ page, inputs }) {
  return page(inputs)
}
