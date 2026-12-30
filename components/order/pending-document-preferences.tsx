'use client'

import { useEffect, useRef, useState, useTransition, type ReactNode } from 'react'
import { useDocumentAutosave } from './use-document-autosave'
import { savePendingDocumentPreferences } from '../../app/order/document-preferences-actions'
import { preferenceSelection, preferenceSelectionKey, validPreferenceSelection, type PendingDocumentPreferences as Contract } from '../../lib/order/pending-document-preferences'
import type { UnifiedPreferences } from '../../lib/order/unified-order-state'
import { finishingIssue, type FinishingAvailability } from '../../lib/order/finishing-semantics'
import { UnifiedPendingPreferences, useUnifiedOrder } from './unified-order-workflow'

export function PendingDocumentPreferences({ actor, id, service, contract, finishingAvailability, staged, onStage, onSaved, disabled = false, feedback }: {
  feedback?: ReactNode; actor: 'registered' | 'guest' | 'manual'; id: string; service: string; contract: Contract | null
  finishingAvailability?: FinishingAvailability[] | null; staged?: UnifiedPreferences
  onStage?: (next: UnifiedPreferences) => void; onSaved?: () => void; disabled?: boolean
}) {
  const workflow = useUnifiedOrder()
  const [ack, setAck] = useState<{ source: string; value: Contract } | null>(null)
  const [message, setMessage] = useState('')
  const [pending, startTransition] = useTransition()
  const flight = useRef(false), mounted = useRef(true)
  useEffect(() => { mounted.current = true; return () => { mounted.current = false } }, [])
  const baseline = ack && ack.value.submission_id === id && ack.value.branch_id === contract?.branch_id && ack.source === contract.revision ? ack.value : contract
  const automatic = actor === 'registered' && !!workflow?.autosave
  // Preview defaults without writing an empty draft or replacing an existing selection.
  const defaults: UnifiedPreferences = automatic
    ? { paperSize: service === 'colored_print' && baseline?.preferences.paperStock ? 'a4' : 'short', copies: '1' }
    : {}
  const saved = preferenceSelection(service, { ...defaults, ...baseline?.preferences })
  const preferences = preferenceSelection(service, { ...saved, ...(staged ?? workflow?.preferences) })
  const needsSave = !baseline || preferenceSelectionKey(service, preferences) !== preferenceSelectionKey(service, saved)
  const stockIssue = finishingIssue(baseline?.finishing_availability ?? finishingAvailability, preferences.finishingCode, preferences.finishingQuantity)
  const autosave = useDocumentAutosave(automatic, preferenceSelectionKey(service, preferences),
    !stockIssue && !!baseline && needsSave && validPreferenceSelection(service, preferences),
    pending || disabled || !!workflow?.frozen || !!workflow?.savingPreferences, save)
  function save() {
    if (stockIssue || !baseline || flight.current || pending || disabled || !needsSave || !validPreferenceSelection(service, preferences)) return
    if (automatic) {
      autosave.begin()
      workflow?.beginPreferences?.()
    }
    flight.current = true; setMessage('')
    startTransition(async () => {
      try {
        const result = await savePendingDocumentPreferences(actor, id, service, baseline.branch_id, baseline.revision, preferences)
        if (!mounted.current) return
        if (!result.ok) { if (autosave.isLatest()) setMessage(result.message); return }
        setAck({ source: contract!.revision, value: result.value })
        if (!autosave.isLatest()) return
        if (onSaved) onSaved()
        else if (automatic && workflow?.acknowledgePending) workflow.acknowledgePending()
        else workflow?.saved()
      } catch { if (mounted.current && autosave.isLatest()) setMessage('Print preferences could not be saved. Your selections are retained; try again.') }
      finally { flight.current = false; if (automatic) workflow?.finish() }
    })
  }
  return <UnifiedPendingPreferences service={service} staged={preferences} onStage={onStage} disabled={disabled || (pending && !automatic)}
    finishingAvailability={baseline?.finishing_availability ?? finishingAvailability}
    footer={<div className="sm:col-span-2">{feedback}{message && <p role="alert" className="mb-3 text-sm text-red-800">{message}</p>}
      {automatic && <p role="status" className="text-sm text-slate-600">
        {pending || (automatic && needsSave && !stockIssue && !message && validPreferenceSelection(service, preferences)) ? 'Saving preferences…' : !needsSave && baseline?.preferences.paperSize ? 'Preferences saved' : 'Changes save automatically.'}
      </p>}
      {(!automatic || (message && !pending && !stockIssue)) && <button type="button" onClick={save} disabled={!!stockIssue || !baseline || pending || disabled || workflow?.preferencesReady === false || !needsSave || !validPreferenceSelection(service, preferences)}
        className="min-h-11 w-full rounded-lg border border-[#4774f6] bg-white px-5 font-semibold text-[#315fdc] focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-40 sm:w-1/2">{pending ? 'Saving…' : automatic ? 'Retry' : 'Save'}</button>}</div>} />
}
