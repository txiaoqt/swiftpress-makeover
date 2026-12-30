'use client'
import Link from '@/web/link'
import { useRouter } from '@/web/nav'
import { startTransition, useCallback, useId, useMemo, useRef, useState, useEffect, useTransition } from 'react'
import { loadCustomerNotificationRefreshAction, markAllNotificationsReadAction, markNotificationReadAction } from '../../app/notifications/actions'
import { notificationHref, type JsonValue, type NotificationRole, type NotificationSnapshot } from '../../lib/notifications/types'
import { customerOrderRefreshPath, customerRefreshSnapshot } from '../../lib/notifications/customer-refresh'
import { useSyncRefresh } from '../../lib/sync/use-sync-refresh'
import { usePrivateBroadcastRefresh } from '../../lib/sync/use-private-broadcast-refresh'
import { createClient } from '../../lib/supabase/client'
export function NotificationBadge({ count }: { count: number }) {
  return count > 0 ? <span className="absolute -right-1 -top-1 rounded-full bg-red-600 px-1.5 text-[10px] font-bold text-white"><span className="sr-only">Unread: </span>{count > 99 ? '99+' : count}</span> : null
}
function display(value: JsonValue): string { return value === null ? '—' : typeof value === 'boolean' ? (value ? 'Yes' : 'No') : typeof value === 'object' ? JSON.stringify(value) : String(value) }
export function NotificationList({ snapshot, role, compact = false, onNavigate, onMarkedAll }: { snapshot: NotificationSnapshot; role: NotificationRole; compact?: boolean; onNavigate?: () => void; onMarkedAll?: () => void }) {
  const router = useRouter()
  const [pending, startTransition] = useTransition()
  const inFlight = useRef(false)
  const [feedback, setFeedback] = useState('')
  const [readIds, setReadIds] = useState<Set<string>>(new Set())
  const [markedSnapshot, setMarkedSnapshot] = useState<NotificationSnapshot | null>(null)
  const allRead = markedSnapshot === snapshot
  const viewAll = role === 'customer' ? '/notifications' : role === 'branch_admin' ? '/staff/notifications' : '/super-admin/notifications'
  function markRead(id: string) {
    if (inFlight.current) return
    inFlight.current = true
    startTransition(async () => {
      try {
        const result = await markNotificationReadAction(role, id)
        setFeedback(result.status === 'success' ? 'Marked as read.' : result.status === 'missing' ? 'Notifications are temporarily unavailable.' : 'Unable to mark this notification as read.')
        if (result.status === 'success') { setReadIds(previous => new Set(previous).add(id)); router.refresh() }
      } finally { inFlight.current = false }
    })
  }
  function markAllRead() {
    if (inFlight.current || snapshot.status !== 'loaded' || allRead || snapshot.unreadCount === 0) return
    inFlight.current = true
    startTransition(async () => {
      try {
        const result = await markAllNotificationsReadAction(role)
        setFeedback(result.status === 'success' ? 'All notifications marked as read.' : result.status === 'missing' ? 'Notifications are temporarily unavailable.' : 'Unable to mark all notifications as read.')
        if (result.status === 'success') {
          setMarkedSnapshot(snapshot)
          onMarkedAll?.()
          router.refresh()
        }
      } finally { inFlight.current = false }
    })
  }
  return <div className="text-slate-800">
    {snapshot.status === 'loaded' && snapshot.unreadCount > 0 && !allRead ? <div className="mb-3 flex justify-end"><button type="button" disabled={pending} onClick={markAllRead} className="rounded text-sm font-semibold text-blue-800 underline outline-none focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">Mark All as Read</button></div> : null}
    <p role="status" className="text-sm">{feedback}</p>
    {snapshot.status !== 'loaded' ? <p className="py-6 text-sm">{snapshot.status === 'missing' ? 'Notifications are temporarily unavailable.' : 'Unable to load notifications. Please try again on your next visit.'}</p> : snapshot.notifications.length === 0 ? <p className="py-6 text-sm">No notifications yet.</p> : <ul className={compact ? 'max-h-[55vh] divide-y divide-slate-200 overflow-y-auto' : 'space-y-4'}>
      {snapshot.notifications.slice(0, compact ? 5 : 50).map(item => {
        const unread = !allRead && item.readAt === null && !readIds.has(item.id)
        const href = notificationHref(item, role)
        return <li key={item.id} className={`py-4 ${compact ? '' : 'rounded-xl border border-slate-200 px-5'} ${unread ? 'bg-blue-50/60' : 'bg-white'}`}>
          <div className="flex items-start justify-between gap-3"><h3 className="text-sm font-bold">{item.title}</h3><span className="shrink-0 text-xs font-semibold">{unread ? 'Unread' : 'Read'}</span></div>
          <p className="mt-1 text-sm leading-6">{item.body}</p><time dateTime={item.createdAt} className="text-xs text-slate-500">{item.createdLabel}</time>
          {!compact && item.data.order_reference ? <p className="mt-2 text-sm">Order: {display(item.data.order_reference)}{role === 'customer' ? ` · ${item.type.replaceAll('_', ' ')}` : ` · Revision ${display(item.data.revision_version)}`}</p> : null}
          {!compact && item.type === 'tarpaulin_changes_requested' ? <p className="mt-2 whitespace-pre-wrap text-sm">Requested changes: {display(item.data.change_request)}</p> : null}
          {!compact && item.type.startsWith('inventory_') ? <p className="mt-2 text-sm">{display(item.data.branch_name)} · {display(item.data.item_display_name)} ({display(item.data.item_code)}) · Quantity {display(item.data.quantity_on_hand)} {display(item.data.base_unit)} · Threshold {display(item.data.minimum_threshold)} {display(item.data.base_unit)}</p> : null}
          {!compact && item.type.startsWith('interbranch_transfer_') ? <p className="mt-2 text-sm">Requesting branch: {display(item.data.requesting_branch_name ?? item.data.requesting_branch_id)} | Fulfilling branch: {display(item.data.fulfilling_branch_name ?? item.data.fulfilling_branch_id)} | {display(item.data.item_display_name ?? item.data.inventory_item_id)} | {display(item.data.selected_quantity)} {display(item.data.selected_unit)} | {display(item.data.status ?? item.data.decision ?? 'requested')}{item.data.rejection_reason ? ` | ${display(item.data.rejection_reason)}` : ''}</p> : null}
          {!compact && item.changes.length > 0 ? <dl className="mt-3 space-y-2 text-sm">{item.changes.map(change => <div key={change.field}><dt className="font-semibold">{change.field_label}</dt><dd className="break-words">{display(change.old_value)} → {display(change.new_value)}{change.unit ? ` ${change.unit}` : ''}</dd></div>)}</dl> : null}
          <div className="mt-3 flex flex-wrap gap-4 text-sm">{href ? <Link href={href} onClick={onNavigate} className="rounded font-semibold text-blue-800 underline outline-none focus-visible:ring-2 focus-visible:ring-blue-600">{item.type.startsWith('inventory_') ? 'View inventory' : item.type.startsWith('interbranch_transfer_') ? 'View stock request' : 'View order'}</Link> : null}{unread ? <button type="button" disabled={pending} onClick={() => markRead(item.id)} className="rounded font-semibold text-blue-800 underline outline-none focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">Mark read</button> : null}</div>
        </li>
      })}
    </ul>}
    {compact ? <Link href={viewAll} onClick={onNavigate} className="mt-4 inline-block rounded text-sm font-bold text-blue-800 underline outline-none focus-visible:ring-2 focus-visible:ring-blue-600">View all notifications</Link> : <p className="mt-4 text-xs text-slate-500">Showing up to 50 newest notifications.</p>}
  </div>
}
export function NotificationBell({ profileId, initial, subscribeInvalidations }: { profileId: string; initial: NotificationSnapshot; subscribeInvalidations?: (invalidate: () => void) => () => void }) {
  const router = useRouter()
  const scope = `customer:${profileId}`
  const [open, setOpen] = useState(false)
  const [refreshed, setRefreshed] = useState<{ scope: string; initial: NotificationSnapshot; value: NotificationSnapshot } | null>(null)
  const [loadingScope, setLoadingScope] = useState<string | null>(null)
  const mounted = useRef(false)
  const opening = useRef(0)
  const running = useRef<{ opening: number; scope: string; initial: NotificationSnapshot } | null>(null)
  const container = useRef<HTMLDivElement>(null)
  const button = useRef<HTMLButtonElement>(null)
  const panelId = useId()
  const requestRefresh = useSyncRefresh(scope, async (signal) => {
    const request = { opening: opening.current, scope, initial }
    const path = typeof window === 'undefined' ? '' : window.location.pathname
    const query = typeof window === 'undefined' ? '' : window.location.search
    running.current = request
    const result = await loadCustomerNotificationRefreshAction()
    if (signal.aborted || !mounted.current || request.scope !== scope || request.initial !== initial) return
    const value = customerRefreshSnapshot(profileId, result)
    setRefreshed({ scope, initial, value })
    if (value.status === 'loaded' && customerOrderRefreshPath(path)
      && window.location.pathname === path && window.location.search === query) router.refresh()
  }, () => {
    const request = running.current
    if (!mounted.current || request?.opening !== opening.current || request.scope !== scope || request.initial !== initial) return
    setRefreshed({ scope, initial, value: { status: 'error', notifications: [], unreadCount: 0 } })
  })
  const invalidate = useCallback(() => { startTransition(() => { void requestRefresh() }) }, [requestRefresh])
  const broadcastClient = useMemo(() => createClient(), [])
  usePrivateBroadcastRefresh(broadcastClient, {
    accountId: profileId, authRole: 'authenticated', profileRole: 'customer', profileActive: true,
    branchId: null, branchActive: false, topics: [`swiftpress:notification:customer:${profileId}`],
  }, async () => { await requestRefresh() }, () => {})
  useEffect(() => subscribeInvalidations?.(invalidate), [subscribeInvalidations, invalidate, scope])
  const close = useCallback(() => {
    setLoadingScope(null)
    setOpen(false)
  }, [])
  // Each explicit opening requests an authoritative snapshot.
  function toggle() {
    if (open) { close(); return }
    const requestedOpening = ++opening.current
    setOpen(true)
    setLoadingScope(scope)
    startTransition(() => {
      void requestRefresh().then(() => {
        if (mounted.current && opening.current === requestedOpening) setLoadingScope(null)
      })
    })
  }
  useEffect(() => {
    mounted.current = true
    return () => { mounted.current = false; opening.current += 1 }
  }, [scope])
  useEffect(() => {
    if (!open) return
    function outside(event: PointerEvent) { if (!container.current?.contains(event.target as Node)) close() }
    function escape(event: KeyboardEvent) { if (event.key === 'Escape') { close(); button.current?.focus() } }
    document.addEventListener('pointerdown', outside); document.addEventListener('keydown', escape)
    return () => { document.removeEventListener('pointerdown', outside); document.removeEventListener('keydown', escape) }
  }, [open, close])
  const current = refreshed?.scope === scope && refreshed.initial === initial ? refreshed.value : initial
  return <div ref={container} className="relative">
    <button ref={button} type="button" onClick={toggle} aria-label="Notifications" aria-expanded={open} aria-controls={panelId} className="relative grid size-11 place-items-center rounded-lg outline-none hover:bg-blue-100/20 focus-visible:ring-2 focus-visible:ring-current"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" className="size-5"><path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9M10 21h4" /></svg><NotificationBadge count={current.unreadCount} /></button>
    {open ? <section id={panelId} aria-label="Notifications" aria-busy={loadingScope === scope} className="mobile-notification-panel absolute right-0 top-12 z-50 w-[min(22rem,calc(100vw-2rem))] rounded-xl border border-slate-200 bg-white p-5 text-slate-800 shadow-2xl"><div className="flex justify-between"><h2 className="font-bold">Notifications</h2><button type="button" aria-label="Close notifications" onClick={() => { close(); button.current?.focus() }} className="rounded px-2 outline-none focus-visible:ring-2 focus-visible:ring-blue-600">×</button></div><NotificationList snapshot={current} role="customer" compact onNavigate={close} onMarkedAll={invalidate} /></section> : null}
  </div>
}
