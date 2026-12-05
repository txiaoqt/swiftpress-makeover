'use client'

import { useEffect, useState, type ReactNode } from 'react'
import { createClient } from '../lib/supabase/client'

// Browser tabs share the Supabase cookie/session. Hide the previous account's
// tree before re-entering server authorization; this does not grant any access.
export function SessionChangeBoundary({ children }: { children: ReactNode }) {
  const [changed, setChanged] = useState(false)
  useEffect(() => {
    let known = false
    let subject: string | null = null
    let navigating = false
    let disposed = false
    let checking = false
    const client = createClient()
    const observe = (next: string | null) => {
      if (!known) { known = true; subject = next; return }
      if (next === subject || navigating || disposed) return
      subject = next
      if (!/^\/(?:account|branch-selection|dashboard|files|notifications|order|orders|staff|super-admin)(?:\/|$)/.test(window.location.pathname)) return
      navigating = true
      setChanged(true)
      // Leave the Auth callback before navigation; never call another Auth API
      // while its session lock is held. No sign-out or draft mutation occurs.
      window.setTimeout(() => { if (!disposed) window.location.replace(next === null ? '/login' : '/auth/session') }, 0)
    }
    const { data: { subscription } } = client.auth.onAuthStateChange((_event, session) => observe(session?.user.id ?? null))
    // SSR sign-in writes shared cookies without necessarily broadcasting an SDK
    // event. Foreground reads detect that change too, without a polling timer.
    const foreground = async () => {
      if (checking || disposed || document.visibilityState === 'hidden') return
      checking = true
      try {
        const { data, error } = await client.auth.getSession()
        if (!error && !disposed) observe(data.session?.user.id ?? null)
      } catch { /* Keep the last tree; the protected server still verifies every action. */ }
      finally { checking = false }
    }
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
  }, [])
  return changed ? <p role="status">Account changed. Loading current access.</p> : children
}
