'use client'
import { useEffect, useRef, useState } from 'react'
import type { UnifiedPreferences } from './unified-order-state'
import { documentPreferenceKey, readDocumentPreferences, writeDocumentPreferences, type DocumentPreferenceScope } from './document-preferences'

const browserStorage = () => window.sessionStorage

export function useDocumentPreferences(scope: DocumentPreferenceScope | null) {
  const key = scope ? documentPreferenceKey(scope) : null
  const role = scope?.role, submissionId = scope?.submissionId, service = scope?.service
  const [loaded, setLoaded] = useState<{ key: string | null; value: UnifiedPreferences }>({ key: null, value: {} })
  const latest = useRef<{ key: string | null; value: UnifiedPreferences }>({ key: null, value: {} })
  useEffect(() => {
    if (!key || !role || !submissionId || !service) return
    let disposed = false
    queueMicrotask(() => {
      if (disposed) return
      const next = { key, value: readDocumentPreferences({ role, submissionId, service }, browserStorage) }
      latest.current = next
      setLoaded(next)
    })
    return () => { disposed = true }
  }, [key, role, submissionId, service])
  const ready = key === null || loaded.key === key
  const preferences = key !== null && ready ? loaded.value : {}
  function stage(next: UnifiedPreferences) {
    if (!scope || !key || latest.current.key !== key) return
    const value = writeDocumentPreferences(scope, { ...latest.current.value, ...next }, browserStorage)
    latest.current = { key, value }
    setLoaded(latest.current)
  }
  function clear() {
    if (!scope || !key || latest.current.key !== key) return
    latest.current = { key, value: writeDocumentPreferences(scope, {}, browserStorage) }
    setLoaded(latest.current)
  }
  return { ready, preferences, stage, clear }
}
