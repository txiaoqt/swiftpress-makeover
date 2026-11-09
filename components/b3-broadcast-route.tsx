'use client'

import { usePathname, useRouter, useSearchParams } from 'next/navigation'
import { Suspense, useRef, useState, type ReactNode } from 'react'

import { verifyStaffBroadcastScope } from '../app/staff/broadcast-scope-action'
import { verifySuperBroadcastScope } from '../app/super-admin/configuration/broadcast-scope-action'
import { createClient } from '../lib/supabase/client'
import { sameB3Route, staffB3Topics, superB3Topics } from '../lib/sync/b3-route-topics'
import { publishProtectedRead } from '../lib/sync/guarded-protected-read'
import type { PrivateBroadcastScope } from '../lib/sync/private-broadcast'
import { usePrivateBroadcastRefresh } from '../lib/sync/use-private-broadcast-refresh'

type Props = { accountId: string; branchId?: string; role: 'branch_admin' | 'super_admin'; operationalOnly?: boolean; children: ReactNode }

function ActiveB3Route({ accountId, branchId, role, path, query, topics, children }: Props & {
  path: string; query: string; topics: string[]
}) {
  const router = useRouter()
  const [client] = useState(createClient)
  const [scopeError, setScopeError] = useState(false)
  const [deliveryError, setDeliveryError] = useState(false)
  const lastReportRefreshAt = useRef(0)
  const scope: PrivateBroadcastScope = {
    accountId, authRole: 'authenticated', profileRole: role, profileActive: true,
    branchId: role === 'branch_admin' ? branchId ?? null : null,
    branchActive: role === 'branch_admin', topics,
  }
  const status = usePrivateBroadcastRefresh(client, scope, async signal => {
    try {
      // Reporting aggregates are expensive. Collapse bursts into bounded, trailing
      // refreshes rather than issuing a new report RPC for every queue/order hint.
      // Do not throttle other routes, and never publish a refresh after scope loss.
      if (path === '/staff/reports') {
        const wait = Math.max(0, lastReportRefreshAt.current + 15_000 - Date.now())
        if (wait > 0) {
          await new Promise<void>(resolve => {
            const finish = () => { clearTimeout(timer); signal.removeEventListener('abort', finish); resolve() }
            const timer = setTimeout(finish, wait)
            signal.addEventListener('abort', finish, { once: true })
            if (signal.aborted) finish()
          })
        }
        if (signal.aborted) return
        lastReportRefreshAt.current = Date.now()
      }
      await publishProtectedRead(signal,
        () => role === 'branch_admin' ? verifyStaffBroadcastScope(accountId, branchId!) : verifySuperBroadcastScope(accountId),
        authorized => {
          if (!authorized) { setScopeError(true); return }
          if (sameB3Route(path, query, window.location.pathname, window.location.search)) {
            router.refresh()
            setDeliveryError(false)
          }
        })
    } catch {
      if (!signal.aborted) setScopeError(true)
    }
  }, () => { setDeliveryError(true) })
  if (status === 'inactive' || scopeError) return <p role="alert">Access changed or live refresh failed. Reload this page.</p>
  return <>
    {status === 'unavailable' && <p role="status" className="sr-only">Live updates are unavailable. Reload this page for current data.</p>}
    {deliveryError && <p role="status" className="sr-only">Live updates failed. Reload this page for current data.</p>}
    {children}
  </>
}

function RouteSelector(props: Props) {
  const path = usePathname()
  const query = useSearchParams().toString()
  const topics = props.role === 'branch_admin' && props.branchId ? staffB3Topics(path, props.branchId)
    : props.role === 'super_admin' ? superB3Topics(path, props.operationalOnly) : []
  if (topics.length === 0) return props.children
  return <ActiveB3Route key={`${path}?${query}`} {...props} path={path} query={query} topics={topics} />
}

export function B3BroadcastRoute(props: Props) {
  return <Suspense fallback={<p role="status">Loading current view…</p>}><RouteSelector {...props} /></Suspense>
}
