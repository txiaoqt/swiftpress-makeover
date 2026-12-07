'use client'

import { createContext, useContext, useEffect, type ReactNode } from 'react'

const LifecycleEnabled = createContext(false)
const WriteTrackingEnabled = createContext(false)
const ExclusiveWritesEnabled = createContext(false)
export function useRegisteredDraftLifecycle() { return useContext(LifecycleEnabled) }
export function useRegisteredDraftWriteTracking() { return useContext(WriteTrackingEnabled) }
export function useRegisteredDraftExclusiveWrites() { return useContext(ExclusiveWritesEnabled) }

/** Each mounted document gets a fresh participant, including cloned tabs.
 * Close is only a hint; the database owns the 15-minute grace. Neither hidden
 * visibility nor React cleanup means that an ordering session was abandoned.
 */
export function RegisteredDraftParticipation({ submissionId, children, trackWrites = false, exclusiveWrites = false, endpoint = '/api/order/draft-participation' }: {
  submissionId: string; children: ReactNode; trackWrites?: boolean; exclusiveWrites?: boolean
  endpoint?: '/api/order/draft-participation' | '/api/order/customer-participation' | '/guest/api/order/draft-participation'
}) {
  useEffect(() => {
    const participantId = crypto.randomUUID()
    let generation: string | null = null
    let stopped = false
    let pending = false
    const lifetime = new AbortController()
    async function notify(action: 'join' | 'renew' | 'close', keepalive = false) {
      if (stopped || pending || (action !== 'join' && generation === null)) return
      pending = true
      try {
        const response = await fetch(endpoint, {
          method: 'POST', credentials: 'same-origin', keepalive,
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ submissionId, participantId, generation, action }),
          signal: AbortSignal.any([lifetime.signal, AbortSignal.timeout(5_000)]),
        })
        // A terminal rejection cannot be repaired by another heartbeat from
        // this mounted participant. A fresh document gets its own identity.
        if ([401, 403, 404, 409].includes(response.status)) {
          stopped = true
          window.clearInterval(timer)
          return
        }
        if (response.ok) {
          const value: unknown = await response.json()
          if (!stopped && value && typeof value === 'object' && 'generation' in value &&
              typeof value.generation === 'string') generation = value.generation
        }
      } catch { /* A lost close/join/renew never supplies deletion authority. */ }
      finally { pending = false }
    }
    void notify('join')
    // Participation renewal is distinct from cleanup scheduling. Hidden tabs
    // remain participants; no visibilitychange/beforeunload cancellation exists.
    const timer = window.setInterval(() => void notify(generation ? 'renew' : 'join'), 4 * 60_000)
    const onPageHide = (event: PageTransitionEvent) => {
      if (!event.persisted) void notify('close', true)
    }
    const onPageShow = () => void notify(generation ? 'renew' : 'join')
    window.addEventListener('pagehide', onPageHide)
    window.addEventListener('pageshow', onPageShow)
    return () => {
      stopped = true
      lifetime.abort()
      window.clearInterval(timer)
      window.removeEventListener('pagehide', onPageHide)
      window.removeEventListener('pageshow', onPageShow)
    }
  }, [submissionId, endpoint])
  return <LifecycleEnabled.Provider value={true}>
    <WriteTrackingEnabled.Provider value={trackWrites}>
      <ExclusiveWritesEnabled.Provider value={exclusiveWrites}>{children}</ExclusiveWritesEnabled.Provider>
    </WriteTrackingEnabled.Provider>
  </LifecycleEnabled.Provider>
}
