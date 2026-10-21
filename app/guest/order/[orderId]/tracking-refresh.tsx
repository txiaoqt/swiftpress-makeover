'use client'

import { createClient } from '@supabase/supabase-js'
import { useEffect, useRef, useState, useTransition } from 'react'
import { useRouter } from 'next/navigation'
import { startGuestTracking, type GuestLease } from '../../../../lib/guest/realtime-tracking'
import { getSupabasePublicConfig } from '../../../../lib/supabase/config'

export function TrackingRefresh({ complete, orderId }: { complete: boolean; orderId: string }) {
  const router = useRouter()
  const [connectedOrder, setConnectedOrder] = useState<string | null>(null)
  const [refreshPending, startRefresh] = useTransition()
  const finishRefresh = useRef<(() => void) | null>(null)
  useEffect(() => {
    if (!refreshPending) { finishRefresh.current?.(); finishRefresh.current = null }
  }, [refreshPending])
  useEffect(() => {
    if (complete) return
    let active = true
    const stop = startGuestTracking(orderId, {
      authorize: async signal => {
        const response = await fetch(`/guest/order/${encodeURIComponent(orderId)}/realtime`, {
          method: 'POST', credentials: 'same-origin', cache: 'no-store', signal: AbortSignal.any([signal, AbortSignal.timeout(10_000)]),
          headers: { 'X-Swiftpress-Guest-Sync': '1' },
        })
        if (response.status === 401) return 'ended'
        if (!response.ok) return null
        return await response.json() as GuestLease
      },
      connect: (lease, event, ready) => {
        const { url, publishableKey } = getSupabasePublicConfig()
        let token = lease.token
        // Separate client: no cookie store, Auth user or signed-in profile session.
        const client = createClient(url, publishableKey, {
          accessToken: async () => token,
          auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
          realtime: { reconnectAfterMs: tries => Math.min(30_000, 5_000 * tries) },
        })
        const channel = client.channel(lease.topic, { config: { private: true } })
          .on('broadcast', { event: 'invalidate' }, message => event(message.payload))
          .subscribe(status => ready(status === 'SUBSCRIBED'))
        return {
          renew: async value => { token = value; await client.realtime.setAuth(value) },
          close: () => { void client.removeChannel(channel); client.realtime.disconnect() },
        }
      },
      refresh: () => new Promise<void>(resolve => {
        finishRefresh.current = resolve
        startRefresh(() => router.refresh())
      }),
      ready: value => { if (active) setConnectedOrder(value ? orderId : null) },
      ended: () => { if (active) router.replace('/guest/session-ended') },
      now: Date.now,
    })
    return () => { active = false; stop(); finishRefresh.current?.(); finishRefresh.current = null }
  }, [complete, orderId, router, startRefresh])
  return <p className="text-xs text-slate-500">{complete ? 'Order completed.' : connectedOrder === orderId
    ? 'Status updates securely while connected.' : 'Status refreshes securely every 15 seconds.'}</p>
}
