'use client'

import { useEffect, useLayoutEffect, useRef } from 'react'

/** Only a new selection may schedule a write. A failed attempt needs an
 * explicit retry or another edit, even if the screen is revalidated. */
export function useDocumentAutosave(enabled: boolean, key: string, dirty: boolean, busy: boolean, onSave?: () => void) {
  const form = useRef<HTMLFormElement>(null)
  const callback = useRef(onSave)
  useLayoutEffect(() => { callback.current = onSave })
  const latest = useRef<string | null>(key)
  const attempted = useRef<string | null>(null)
  useLayoutEffect(() => {
    latest.current = key
    if (!dirty || attempted.current !== key) attempted.current = null
    return () => { latest.current = null }
  }, [key, dirty])

  useEffect(() => {
    if (!enabled || !dirty || busy || attempted.current === key) return
    const timer = setTimeout(() => {
      if (latest.current === key && (callback.current || form.current?.checkValidity())) {
        attempted.current = key
        if (callback.current) callback.current()
        else form.current?.requestSubmit()
      }
    }, 300)
    return () => clearTimeout(timer)
  }, [enabled, dirty, busy, key])

  return {
    form,
    begin() { attempted.current = key },
    isLatest: () => !enabled || latest.current === key,
  }
}
