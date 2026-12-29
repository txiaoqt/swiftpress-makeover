'use client'

import { useEffect, useState, type ReactNode } from 'react'
import { createClient } from '../lib/supabase/client'

// Browser tabs share the Supabase cookie/session. Hide the previous account's
// tree before re-entering server authorization; this does not grant any access.
export function SessionChangeBoundary({ children, onIdentityChange }: {
  children: ReactNode
  onIdentityChange?: () => void
}) {
  const [changed, setChanged] = useState(false)
  useEffect(() => {
    let known = false
    let subject: string | null = null
    let navigating = false
    let disposed = false
    let checking = false
    let revision = 0
    const client = createClient()
    const observe = (next: string | null) => {
      // INITIAL_SESSION may be empty while the browser initializes or recovers
      // the SSR cookie session. Absence is not a previous account identity.
      if (!known) {
        if (next !== null) { known = true; subject = next }
        return
      }
      if (next === subject || navigating || disposed) return
      subject = next
      onIdentityChange?.()
      if (!/^\/(?:account|branch-selection|dashboard|files|notifications|order|orders|staff|super-admin)(?:\/|$)/.test(window.location.pathname)) return
      navigating = true
      setChanged(true)
      // Leave the Auth callback before navigation; never call another Auth API
      // while its session lock is held. No sign-out or draft mutation occurs.
      window.setTimeout(() => { if (!disposed) window.location.replace(next === null ? '/login' : '/auth/session') }, 0)
    }
    // SSR sign-in writes shared cookies without necessarily broadcasting an SDK
    // event. Foreground reads detect that change too, without a polling timer.
    const foreground = async () => {
      if (checking || disposed || document.visibilityState === 'hidden') return
      checking = true
      const started = revision
      const path = window.location.pathname
      const stale = () => disposed || navigating || started !== revision || path !== window.location.pathname
      try {
        const { data, error } = await client.auth.getSession()
        if (error || stale()) return
        if (data.session) {
          observe(data.session.user.id)
        } else if (known) {
          // A temporary empty browser read is not a logout. Verify outside the
          // Auth callback; a provider failure preserves the active order tree.
          const verified = await client.auth.getUser()
          if (stale()) return
          if (!verified.error) observe(verified.data.user?.id ?? null)
          else if (verified.error.name === 'AuthSessionMissingError') observe(null)
        }
      } catch { /* Keep the last tree; the protected server still verifies every action. */ }
      finally { checking = false }
    }
    const { data: { subscription } } = client.auth.onAuthStateChange((event, session) => {
      // Even a same-account refresh supersedes an earlier foreground read.
      revision++
      if (disposed || navigating) return
      if (session) observe(session.user.id)
      else if (event === 'SIGNED_OUT') observe(null)
      // INITIAL_SESSION null (including SDK initialization failure) cannot
      // establish a different identity or interrupt a server-rendered order.
    })
    window.addEventListener('focus', foreground)
    window.addEventListener('pageshow', foreground)
    document.addEventListener('visibilitychange', foreground)
    return () => {
      disposed = true
      subscription.unsubscribe()
      window.removeEventListener('focus', foreground)
      window.removeEventListener('pageshow', foreground)
      document.removeEventListener('visibilitychange', foreground)
    }
  }, [onIdentityChange])
  return changed ? <p role="status">Account changed. Loading current access.</p> : children
}
