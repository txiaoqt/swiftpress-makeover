'use client'

import { createContext, useContext, useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import { configurationSelectionKey, type SavedSelection } from '../../lib/order/configuration-save'

const SavedQuotation = createContext({ saved: false, revision: '' })
export function ConfigurationSaveProvider({ saved, revision, children }: { saved: boolean; revision: string; children: ReactNode }) {
  return <SavedQuotation.Provider value={{ saved, revision }}>{children}</SavedQuotation.Provider>
}
/** Per-mounted-order state. Only a successful action or authoritative quote acknowledges a save. */
export function useConfigurationSave(scope: string, selection: unknown, serverSelection: unknown, options?: {
  deferRecheck?: boolean; initiallySaved?: boolean; revision?: string; confirmedCurrent?: boolean; reconcile?: () => void; invalidate?: () => void
}) {
  const quotation = useContext(SavedQuotation)
  const quoted = options?.initiallySaved ?? quotation.saved
  const key = configurationSelectionKey(selection)
  const source = configurationSelectionKey([scope, serverSelection, quoted, options?.revision ?? quotation.revision])
  const [saved, setSaved] = useState<SavedSelection>(() => ({ source, key: quoted ? configurationSelectionKey(serverSelection) : null }))
  const current = saved.source === source ? saved : { source, key: quoted ? configurationSelectionKey(serverSelection) : null }
  if (saved.source !== source) setSaved(current)
  const needsSave = current.key !== key
  const invalidate = options?.invalidate
  useLayoutEffect(() => { if (needsSave) invalidate?.() }, [needsSave, invalidate])
  const reconcile = options?.reconcile
  const rechecked = useRef<string | null>(null)
  const confirmedCurrent = options?.confirmedCurrent === true
  useEffect(() => {
    // Never turn an unverifiable response into an automatic read/retry loop.
    if (needsSave || confirmedCurrent) { rechecked.current = null; return }
    const attempt = configurationSelectionKey([scope, key])
    if (!reconcile || rechecked.current === attempt) return
    const check = () => { rechecked.current = attempt; reconcile() }
    // A click can invalidate the old selection before the new control value commits.
    // Only re-read a genuine revert that survives the edit.
    if (!options?.deferRecheck) { check(); return }
    const timer = setTimeout(check, 180)
    return () => clearTimeout(timer)
  }, [needsSave, confirmedCurrent, reconcile, scope, key, options?.deferRecheck])
  return { needsSave, key, requireSave: () => setSaved(previous => ({ ...previous, key: null })), markSaved: () => setSaved(previous => previous.source === source ? { source, key } : previous) }
}
