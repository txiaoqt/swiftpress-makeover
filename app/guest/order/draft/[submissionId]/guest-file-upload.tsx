'use client'

import { documentInvalidFileMessage, formatBytes } from '../../../../../lib/order/registered-customer-upload-context'
import { claimUnifiedAnalysis, unifiedAnalysisAttemptKey, unifiedFileSetKey } from '../../../../../lib/order/unified-order-state'
import { useAnalysisDispatchRecovery } from '../../../../../lib/order/use-analysis-dispatch-recovery'
import { OrderProcessingStatus } from '../../../../../components/order/order-processing-status'

import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { useRouter } from 'next/navigation'
import { notifyPhotoFileChange } from '../../../../../lib/order/photo-file-events'
import Link from 'next/link'

import { createClient } from '../../../../../lib/supabase/client'
import { parseManagedUpload, uploadManagedFile } from '../../../../../lib/files/managed-upload'
import {
  createGuestAnalysisObserver,
  type GuestAnalysisObservationState,
  type GuestAnalysisStatusResponse,
} from '../../../../../lib/guest/guest-analysis-observation'
import { guestDisplayLabel, readGuestJson, safeGuestMessage } from '../../../../../lib/guest/presentation'
import {
  checkGuestAnalysisServiceReadiness,
  proceedToGuestAnalysis,
  recoverGuestAnalysis,
} from './analysis-actions'

type UploadContext = {
  photo_lifecycle_version?: 1
  submission_id: string
  maximum_file_size_bytes: number
  allowed_extensions: string[]
  allowed_mime_types: string[]
  can_upload_more: boolean
  files: Array<{ id: string; original_file_name: string; validation_status: string; validation_message?: string | null }>
  pending_removals: Array<{ id: string; file_sequence: number; original_file_name: string }>
}

const pendingCheckingMessage = 'Your file is still being checked. We will retry, or you can retry manually.'

export function GuestFileUpload({
  context,
  unified = false,
  serviceCode,
  canProceedToAnalysis,
  photoReady,
  cancelAction,
  exclusiveUploads = false,
}: {
  context: UploadContext
  unified?: boolean
  serviceCode: string
  canProceedToAnalysis: boolean
  photoReady: boolean
  cancelAction: ReactNode
  exclusiveUploads?: boolean
}) {
  const router = useRouter()
  const photoLifecycle = context.photo_lifecycle_version === 1
  const removalBlocks = !photoLifecycle && context.pending_removals.length > 0
  const autoAttempt = useRef('')
  const analysisScope = useRef({ active: true })
  const latestAnalysisState = useRef<GuestAnalysisObservationState>('idle')
  const analysisFileSet = unifiedFileSetKey(context.files)
  useEffect(() => {
    const scope = { active: true }
    analysisScope.current = scope
    return () => { scope.active = false }
  }, [context.submission_id, analysisFileSet])
  const completionRefresh = useRef(false)
  const observedFileSet = useRef(unifiedFileSetKey(context.files))
  const changedFileSetRefresh = useRef<string | null>(null)
  const analysisInFlight = useRef(false)
  const input = useRef<HTMLInputElement>(null)
  const removalDialog = useRef<HTMLDialogElement>(null)
  const cancelUploadRequested = useRef(false)
  const removalInFlight = useRef(false)
  const [selectedRemovalId, setSelectedRemovalId] = useState<string | null>(null)
  const [uploadPhase, setUploadPhase] = useState<'idle' | 'authorizing' | 'uploading' | 'registering'>('idle')
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<'info' | 'warning' | 'error'>('info')
  const [processingFileId, setProcessingFileId] = useState<string | null>(null)
  const [analysisState, setAnalysisState] = useState<GuestAnalysisObservationState>('idle')
  const [analysisBusy, setAnalysisBusy] = useState(false)
  const [analysisCycle, setAnalysisCycle] = useState(0)
  const observeAsActive = useRef(false)
  const attempts = useRef(new Map<string, number>())
  const processing = useRef(false)
  const recoverySeen = useRef<string | null>(null)
  const managedAttempt = useRef<string | null>(null)
  const uploadRecoveryKey = exclusiveUploads && context.can_upload_more && !context.files.some(file => file.validation_status === 'pending')
    ? `${context.submission_id}:${context.files.length}` : null
  const [settledUploadRecovery, setSettledUploadRecovery] = useState<string | null>(null)
  const [failedUploadRecovery, setFailedUploadRecovery] = useState<string | null>(null)
  const uploadRecoveryPending = uploadRecoveryKey !== null && settledUploadRecovery !== uploadRecoveryKey
  const uploadReconciliationBlocked = uploadRecoveryPending || (uploadRecoveryKey !== null && failedUploadRecovery === uploadRecoveryKey)

  async function cancelManagedAttempt(attemptId: string) {
    try {
      const response = await fetch('/guest/api/uploads/register', { method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ cancelAttemptId: attemptId }), signal: AbortSignal.timeout(5_000) })
      const result = await readGuestJson(response)
      return response.ok && result.canceled === true
    } catch { return false }
  }

  useEffect(() => {
    const key = `${context.submission_id}:${context.files.length}`
    if (!exclusiveUploads || !context.can_upload_more || context.files.some((file) => file.validation_status === 'pending') ||
      processing.current || recoverySeen.current === key) return
    recoverySeen.current = key
    processing.current = true
    void (async () => {
      try {
        const response = await fetch('/guest/api/uploads/register', { method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ recover: true, submissionId: context.submission_id }), signal: AbortSignal.timeout(5_000) })
        const result = await readGuestJson(response)
        if (!response.ok || (typeof result.fileId !== 'string' && result.recovered !== false)) throw new Error('Saved upload status unavailable')
        if (typeof result.fileId === 'string') router.refresh()
      } catch { setFailedUploadRecovery(key) /* Retain uncertain writes; never resend bytes. */ }
      finally { processing.current = false; setSettledUploadRecovery(key) }
    })()
  }, [context.submission_id, context.files, context.can_upload_more, exclusiveUploads, router])
  const pendingIds = context.files.filter((file) => file.validation_status === 'pending').map((file) => file.id).join(',')
  useEffect(() => {
    if (!pendingIds || busy) return
    const controller = new AbortController()
    let timer: ReturnType<typeof setTimeout>
    async function retryNext() {
      if (controller.signal.aborted || processing.current) return
      const id = pendingIds.split(',').find((fileId) => (attempts.current.get(fileId) ?? 0) < 5)
      if (!id) return
      attempts.current.set(id, (attempts.current.get(id) ?? 0) + 1)
      processing.current = true
      setProcessingFileId(id)
      try {
        const response = await fetch('/guest/api/uploads/process', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ submissionId: context.submission_id, fileId: id }), signal: AbortSignal.any([controller.signal, AbortSignal.timeout(90_000)]) })
        const result = await readGuestJson(response)
        if (!controller.signal.aborted) {
          setMessage(safeGuestMessage(result.message, 'Checking is temporarily unavailable. Use Retry checking.'))
          setMessageTone(!response.ok || result.status === 'invalid' || result.status === 'unavailable' ? 'error' : result.status === 'pending' ? 'warning' : 'info')
          if (!response.ok || result.status === 'valid' || result.status === 'invalid') attempts.current.set(id, 5)
          router.refresh()
        }
      } catch { if (!controller.signal.aborted) { setMessage('Checking is temporarily unavailable. Use Retry checking.'); setMessageTone('error') } }
      finally { processing.current = false; setProcessingFileId(current => current === id ? null : current); if (!controller.signal.aborted) timer = setTimeout(retryNext, 5000) }
    }
    timer = setTimeout(retryNext, 3000)
    return () => { controller.abort(); clearTimeout(timer) }
  }, [pendingIds, busy, context.submission_id, router])

  const proceedToAnalysis = useCallback(async () => {
    if (analysisInFlight.current || analysisBusy || busy || uploadReconciliationBlocked || !canProceedToAnalysis || removalBlocks) return
    const scope = analysisScope.current
    const isCurrent = () => scope.active && analysisScope.current === scope
    const isCompleted = () => latestAnalysisState.current === 'completed'
    analysisInFlight.current = true
    setAnalysisBusy(true)
    setMessage('')
    setMessageTone('info')
    const deadline = Date.now() + 90_000
    try {
      while (isCurrent()) {
        const readiness = await checkGuestAnalysisServiceReadiness()
        if (!isCurrent()) return
        if (readiness.status === 'expired') {
          router.replace('/guest/session-ended')
          return
        }
        if (isCompleted()) { setAnalysisBusy(false); return }
        if (readiness.status === 'ready') break
        if (readiness.status === 'unavailable' || Date.now() >= deadline) {
          setMessage('Document analysis is temporarily unavailable. Please try again shortly.')
          setMessageTone('error')
          setAnalysisBusy(false)
          return
        }
        await new Promise((resolve) => window.setTimeout(resolve, 4000))
      }
      if (!isCurrent()) return
      const result = await proceedToGuestAnalysis(context.submission_id)
      if (!isCurrent()) return
      if (result.status === 'expired') {
        router.replace('/guest/session-ended')
        return
      }
      if (isCompleted()) { setAnalysisBusy(false); setAnalysisCycle(cycle => cycle + 1); return }
      if (result.status === 'failed') {
        setAnalysisState('failed')
        setMessage('Analysis could not be completed. Please ask SwiftPress staff for assistance.')
        setMessageTone('error')
        setAnalysisBusy(false)
        return
      }
      if (result.status !== 'ready') {
        setMessage(result.status === 'blocked'
          ? 'Every document must be valid and print-ready before analysis can begin.'
          : 'Document analysis is temporarily unavailable. Please try again shortly.')
        setMessageTone(result.status === 'blocked' ? 'warning' : 'error')
        setAnalysisBusy(false)
        return
      }
      observeAsActive.current = true
      setMessage('')
      setMessageTone('info')
      setAnalysisBusy(false)
      setAnalysisCycle((cycle) => cycle + 1)
    } catch {
      if (!isCurrent() || isCompleted()) return
      setMessage('Document analysis is temporarily unavailable. Please try again shortly.')
      setMessageTone('error')
      setAnalysisBusy(false)
    } finally { if (isCurrent()) analysisInFlight.current = false }
  }, [analysisBusy, busy, uploadReconciliationBlocked, canProceedToAnalysis, removalBlocks, context.submission_id, router])


  useEffect(() => {
    if (!['bw_print', 'colored_print', 'book_binding'].includes(serviceCode) || context.files.length === 0) return
    const fileSet = unifiedFileSetKey(context.files)
    if (unified && observedFileSet.current !== fileSet) {
      observedFileSet.current = fileSet
      completionRefresh.current = false
    }
    const observer = createGuestAnalysisObserver({
      initiallyObservedActive: observeAsActive.current,
      readStatus: async (signal) => {
        const response = await fetch(
          `/guest/api/order/draft/${context.submission_id}/analysis-status`,
          { cache: 'no-store', signal: AbortSignal.any([signal, AbortSignal.timeout(10_000)]) },
        )
        const body = await readGuestJson(response)
        if (response.status === 401 || body.state === 'expired') return { state: 'expired' }
        if (!response.ok) throw new Error('Document analysis status is temporarily unavailable.')
        if (unified && typeof body.fileSet === 'string' && body.fileSet !== unifiedFileSetKey(context.files)) {
          // The observer cannot accept a completion for a stale upload projection.
          if (!busy && !processing.current && changedFileSetRefresh.current !== body.fileSet) {
            changedFileSetRefresh.current = body.fileSet
            router.refresh()
          }
          throw new Error('The draft file set is changing.')
        }
        const state = body.state
        if (state !== 'idle' && state !== 'queued' && state !== 'processing' && state !== 'completed' && state !== 'failed') {
          throw new Error('Invalid analysis status response.')
        }
        return { state } as GuestAnalysisStatusResponse
      },
      onState: (state) => {
        latestAnalysisState.current = state
        setAnalysisState(state)
        if (unified && state === 'idle' && canProceedToAnalysis && !uploadReconciliationBlocked && !processing.current && !busy && !analysisBusy && !analysisInFlight.current && !removalBlocks) {
          const key = unifiedAnalysisAttemptKey('guest', context.submission_id, serviceCode, unifiedFileSetKey(context.files))
          if (autoAttempt.current !== key) {
            autoAttempt.current = key
            try {
              if (claimUnifiedAnalysis(window.sessionStorage, key)) void proceedToAnalysis()
              else {
                const scope = analysisScope.current
                setMessage('Checking your saved analysis request.')
                setMessageTone('info')
                void recoverGuestAnalysis(context.submission_id).then(changed => {
                  if (!scope.active || analysisScope.current !== scope) return
                  setAnalysisCycle(cycle => cycle + 1)
                  if (changed === true) router.refresh()
                }).catch(() => {
                  if (scope.active && analysisScope.current === scope && latestAnalysisState.current === 'idle') {
                    setMessage('Analysis status could not be checked. Use Retry analysis.')
                    setMessageTone('warning')
                  }
                })
              }
            } catch { setMessage('Automatic analysis recovery is unavailable. Use Retry analysis.'); setMessageTone('warning') }
          }
        }
        if (unified && state === 'completed' && canProceedToAnalysis) {
          setMessage('')
          setMessageTone('info')
          setAnalysisBusy(false)
          try { window.sessionStorage.removeItem(unifiedAnalysisAttemptKey('guest', context.submission_id, serviceCode, unifiedFileSetKey(context.files))) } catch {}
          if (!completionRefresh.current) { completionRefresh.current = true; router.refresh() }
        }
        if (state === 'queued' || state === 'processing') { observeAsActive.current = true; setMessage(''); setMessageTone('info') }
        if (state === 'failed') {
          setAnalysisBusy(false)
          setMessage('Analysis could not be completed. Please ask SwiftPress staff for assistance.')
          setMessageTone('error')
        }
      },
      onCompleted: () => {
        if (!unified) router.replace(`/guest/order/draft/${context.submission_id}/analysis`)
      },
      onExpired: () => router.replace('/guest/session-ended'),
      onUnavailable: () => { setMessage('Analysis status could not be checked. Reload this page to check the saved result.'); setMessageTone('warning') },
    })
    observer.start()
    return () => observer.stop()
  // An idle observation can finish while upload recovery owns processing.current.
  // Re-observe when that work settles, even if the file identities did not change.
  }, [analysisCycle, canProceedToAnalysis, context.submission_id, context.files, removalBlocks, router, serviceCode, unified, busy, analysisBusy, proceedToAnalysis, uploadReconciliationBlocked, processingFileId])

  const recoveryExhausted = useAnalysisDispatchRecovery(context.submission_id,
    ['bw_print', 'colored_print', 'book_binding'].includes(serviceCode) &&
    (analysisState === 'queued' || analysisState === 'processing' ||
      (unified && analysisState === 'idle' && canProceedToAnalysis)) && !removalBlocks,
    analysisCycle, recoverGuestAnalysis, () => router.refresh(), unifiedFileSetKey(context.files),
    ['bw_print', 'colored_print', 'book_binding'].includes(serviceCode) && context.files.length > 0 && !uploadReconciliationBlocked)

  async function retry(fileId: string) {
    if (busy || processing.current) return
    setBusy(true)
    try {
      const response = await fetch('/guest/api/uploads/process', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ submissionId: context.submission_id, fileId }), signal: AbortSignal.timeout(90_000) })
      const result = await readGuestJson(response)
      setMessage(safeGuestMessage(result.message, 'Checking is temporarily unavailable. Please retry.'))
      setMessageTone(!response.ok || result.status === 'invalid' || result.status === 'unavailable' ? 'error' : result.status === 'pending' ? 'warning' : 'info')
      router.refresh()
    } catch { setMessage('Checking is temporarily unavailable. Please retry.'); setMessageTone('error') }
    finally { setBusy(false) }
  }
  async function removeRequest(payload: { fileId: string } | { path: string }) {
    const response = await fetch('/guest/api/uploads/remove', {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ submissionId: context.submission_id, ...payload }), signal: AbortSignal.timeout(15_000),
    })
    const result = await readGuestJson(response)
    return result.status as string | undefined
  }

  async function removeFile(fileId: string) {
    if (busy || analysisBusy || removalInFlight.current) return
    removalInFlight.current = true
    if (photoLifecycle) notifyPhotoFileChange({ submissionId: context.submission_id, phase: 'pending' })
    removalDialog.current?.close()
    setBusy(true)
    setMessage('Removing file…')
    setMessageTone('info')
    try {
      const status = await removeRequest({ fileId })
      setMessage(status === 'removed' || status === 'already_removed'
        ? 'File removed. You can upload another file.'
        : status === 'protected'
          ? 'This file can no longer be removed because the order has already moved to the next step.'
          : 'Removal could not be completed yet. Retry removal before uploading a replacement.')
      setMessageTone(status === 'removed' || status === 'already_removed' ? 'info' : 'error')
      // Unified Photo refreshes once through its changed event below.
      if (!photoLifecycle || !unified) router.refresh()
    } catch {
      setMessage('Removal could not be completed yet. Retry removal before uploading a replacement.')
      setMessageTone('error')
    } finally {
      removalInFlight.current = false
      if (photoLifecycle) notifyPhotoFileChange({ submissionId: context.submission_id, phase: 'changed' })
      setBusy(false)
      setSelectedRemovalId(null)
    }
  }

  const accept = [...context.allowed_extensions.map((value) => `.${value}`), ...context.allowed_mime_types].join(',')

  async function choose(file: File | undefined) {
    if (!file || busy || uploadRecoveryPending || (uploadRecoveryKey !== null && failedUploadRecovery === uploadRecoveryKey) || processing.current || analysisBusy || removalInFlight.current || removalBlocks || !context.can_upload_more) return
    cancelUploadRequested.current = false
    managedAttempt.current = null
    const extension = file.name.includes('.') ? file.name.split('.').pop()?.toLowerCase() ?? '' : ''
    if (!context.allowed_extensions.includes(extension) || !context.allowed_mime_types.includes(file.type) || file.size <= 0 || file.size > context.maximum_file_size_bytes) {
      setMessage('Choose a supported file within this service’s size limit.'); setMessageTone('error'); if (input.current) input.current.value = ''; return
    }
    setBusy(true); setMessage('Preparing a secure upload…'); setMessageTone('info')
    setUploadPhase('authorizing')
    try {
      const authorization = await fetch('/guest/api/uploads/authorize', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ submissionId: context.submission_id, originalFileName: file.name, mimeType: file.type, sizeBytes: file.size }), signal: AbortSignal.timeout(15_000) })
      const authorized = await readGuestJson(authorization)
      const managed = parseManagedUpload(authorized, context.submission_id)
      managedAttempt.current = managed?.attempt_id ?? null
      const legacyPath = typeof authorized.path === 'string' ? authorized.path : ''
      const legacyToken = typeof authorized.token === 'string' ? authorized.token : ''
      if (!authorization.ok || (!managed && (typeof authorized.path !== 'string' || typeof authorized.token !== 'string'))) throw new Error(safeGuestMessage(authorized.message, 'Secure upload is unavailable. Please refresh and retry.'))
      if (cancelUploadRequested.current) {
        if (managed && !await cancelManagedAttempt(managed.attempt_id)) {
          setMessage('Cancellation is pending. Refresh to check your files.'); router.refresh(); return
        }
        setMessage('Upload canceled. Refresh to check your files.'); return
      }
      setUploadPhase('uploading')
      setMessage('Uploading your file securely…'); setMessageTone('info')
      const uploadError = managed ? await uploadManagedFile(managed, file).then(() => null, () => new Error('Upload unavailable'))
        : (await createClient().storage.from('order-files').uploadToSignedUrl(legacyPath, legacyToken, file, { contentType: file.type })).error
      if (cancelUploadRequested.current) {
        if (managed) {
          const canceled = await cancelManagedAttempt(managed.attempt_id)
          setMessage(canceled ? 'Upload canceled.' : 'Cancellation is pending. Refresh to check your files.')
          router.refresh()
          return
        }
        const status = managed ? 'retryable' : await removeRequest({ path: legacyPath })
        setMessage(status === 'removed' || status === 'already_removed'
          ? 'File removed. You can upload another file.'
          : 'Removal could not be completed yet. Retry removal before uploading a replacement.')
        setMessageTone(status === 'removed' || status === 'already_removed' ? 'info' : 'error')
        router.refresh()
        return
      }
      if (uploadError) throw new Error('The upload did not complete. Please try again.')
      setUploadPhase('registering')
      setMessage('Adding the file to your Guest order…'); setMessageTone('info')
      const registration = await fetch('/guest/api/uploads/register', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(managed
        ? { attemptId: managed.attempt_id } : { path: authorized.path, originalFileName: file.name }), signal: AbortSignal.timeout(105_000) })
      const registered = await readGuestJson(registration)
      if (cancelUploadRequested.current) {
        const status = registration.ok && typeof registered.fileId === 'string'
          ? await removeRequest({ fileId: registered.fileId })
          : managed ? 'retryable' : await removeRequest({ path: legacyPath })
        setMessage(status === 'removed' || status === 'already_removed'
          ? 'File removed. You can upload another file.'
          : 'Removal could not be completed yet. Retry removal before uploading a replacement.')
        setMessageTone(status === 'removed' || status === 'already_removed' ? 'info' : 'error')
        router.refresh()
        return
      }
      if (!registration.ok) throw new Error(safeGuestMessage(registered.message, 'The file could not be added. Please refresh before retrying.'))
      setMessage('File uploaded.'); setMessageTone('info'); router.refresh()
    } catch (error) { setMessage(safeGuestMessage(error instanceof Error ? error.message : null, 'The upload did not complete. Please refresh and retry.')); setMessageTone('error') }
    finally { setUploadPhase('idle'); setBusy(false); if (input.current) input.current.value = '' }
  }

  return <>
  <section className="mt-[18px] rounded-xl border border-slate-200 bg-white p-3.5 shadow-sm sm:p-7" aria-labelledby="guest-upload-heading">
    <h2 id="guest-upload-heading" className="text-2xl font-bold text-[#19285f]">{unified && <span aria-hidden="true" className="mr-2.5 inline-grid size-7 place-items-center rounded-full bg-[#0f766e] text-sm text-white">1</span>}{unified ? 'Add files' : 'Upload files'}</h2>
    {removalBlocks ? <p role="status" className="mt-5 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">Finish removing the file before continuing. You can retry removal below.</p> : null}
    {context.can_upload_more && !removalBlocks ? <div onDragOver={event => event.preventDefault()} onDrop={event => { event.preventDefault(); void choose(event.dataTransfer.files[0]) }} className="mt-5 rounded-xl border-2 border-dashed border-[#b9c4e7] bg-[#edf0ff] p-6 text-center transition hover:border-blue-500 focus-within:ring-2 focus-within:ring-blue-600 sm:p-8">
      <span aria-hidden="true" className="mx-auto flex size-16 items-center justify-center rounded-full bg-[#c5d2ff] text-[#315fdc]">{busy ? <span className="size-7 animate-spin rounded-full border-2 border-blue-200 border-t-blue-600" /> : <svg viewBox="0 0 24 24" className="size-8" fill="none" stroke="currentColor" strokeWidth="1.5"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6M12 18v-7m-3 3 3-3 3 3"/></svg>}</span>
      <p className="mt-4 font-semibold text-[#19285f]">{busy ? 'Working…' : 'Drag and drop your file here'}</p>
      <p className="mt-2 text-sm text-slate-600">{context.allowed_extensions.map(value => value.toUpperCase()).join(', ')} · Up to <strong>{formatBytes(context.maximum_file_size_bytes)}</strong></p>
      {uploadRecoveryPending ? <p role="status" className="mt-3 text-sm text-slate-600">Checking for a saved upload...</p> : uploadRecoveryKey !== null && failedUploadRecovery === uploadRecoveryKey ? <p role="alert" className="mt-3 text-sm text-amber-900">Saved upload status could not be checked. <button type="button" className="underline" onClick={() => window.location.reload()}>Reload before uploading</button>.</p> : null}
      <label className="mt-4 inline-block cursor-pointer rounded-lg bg-[#4774f6] px-5 py-3 font-semibold text-white transition hover:bg-[#315fdc]"><input ref={input} type="file" accept={accept} disabled={busy || uploadRecoveryPending || (uploadRecoveryKey !== null && failedUploadRecovery === uploadRecoveryKey)} onChange={event => void choose(event.target.files?.[0])} className="sr-only" />Choose file</label>
    </div> : null}
    {(uploadPhase === 'uploading' || uploadPhase === 'registering') ? <button type="button"
      onClick={() => { cancelUploadRequested.current = true; if (managedAttempt.current) void cancelManagedAttempt(managedAttempt.current); setMessage('Canceling upload…') }}
      className="mt-4 min-h-12 rounded-lg border border-slate-300 px-4 font-semibold text-[#19285f] focus-visible:ring-2 focus-visible:ring-blue-600">
      Cancel upload
    </button> : null}
    {message ? message === pendingCheckingMessage ? <OrderProcessingStatus className="mt-4" label="Checking your file" />
      : messageTone === 'info' ? <OrderProcessingStatus className="mt-4" indicator={busy || processingFileId !== null || message.includes('…') ? 'dots' : 'none'} label={message} />
      : <p role={messageTone === 'error' ? 'alert' : 'status'} className={`mt-4 rounded-xl border p-4 text-sm ${messageTone === 'error' ? 'border-red-200 bg-red-50 text-red-900' : 'border-amber-200 bg-amber-50 text-amber-950'}`}>{message}</p> : null}
    <div className="mt-8 border-t border-slate-200 pt-7"><h2 className="text-2xl font-bold text-[#19285f]">Current Files</h2><p className="mt-2 text-sm text-slate-600">SwiftPress checks uploaded files automatically.</p>
      {context.files.length ? <ul className="mt-4 space-y-3">{context.files.map(file => <li key={file.id} className="flex flex-col gap-3 rounded-xl border border-slate-200 bg-slate-50 p-4 sm:flex-row sm:items-center sm:justify-between"><div className="min-w-0"><span className="break-words font-semibold text-[#19285f]">{file.original_file_name}</span>{file.validation_status === 'invalid' && ['bw_print', 'colored_print', 'book_binding'].includes(serviceCode) ? <p className="mt-1 text-sm text-red-800">{documentInvalidFileMessage(file.validation_message ?? null)}</p> : null}</div><div className="flex shrink-0 flex-wrap items-center gap-3"><span className={`rounded-full px-3 py-1 text-sm font-semibold ${file.validation_status === 'valid' ? 'bg-emerald-100 text-emerald-800' : file.validation_status === 'invalid' ? 'bg-red-100 text-red-800' : 'bg-amber-100 text-amber-800'}`}>{guestDisplayLabel(file.validation_status)}</span>{file.validation_status === 'pending' ? <button type="button" disabled={busy || processingFileId === file.id} onClick={() => retry(file.id)} className="rounded px-2 py-1 text-sm font-semibold text-[#4774f6] underline outline-none focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">Retry checking</button> : null}<button type="button" disabled={busy || analysisBusy}
  onClick={() => { setSelectedRemovalId(file.id); removalDialog.current?.showModal() }}
  className="min-h-11 rounded-lg px-4 text-sm font-semibold text-red-700 outline-none focus-visible:ring-2 focus-visible:ring-red-600 disabled:opacity-50">Remove</button></div></li>)}</ul> : <p className="mt-4 rounded-xl border border-slate-200 bg-slate-50 p-5 text-sm text-slate-600">No files uploaded yet.</p>}
      {removalBlocks ? <ul className="mt-4 space-y-3" aria-label="Pending removals">
        {context.pending_removals.map(file => <li key={file.id} className="flex flex-col gap-3 rounded-xl border border-amber-200 bg-amber-50 p-4 sm:flex-row sm:items-center sm:justify-between">
          <span className="min-w-0 break-words text-sm font-semibold text-amber-950">{file.original_file_name} · Removal pending</span>
          <button type="button" disabled={busy || analysisBusy} onClick={() => void removeFile(file.id)}
            className="min-h-11 rounded-lg px-4 text-sm font-semibold text-[#315fdc] outline-none focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">Retry removal</button>
        </li>)}
      </ul> : null}
    </div>
  </section>
  <dialog ref={removalDialog} aria-labelledby="guest-remove-title" aria-describedby="guest-remove-description"
    onClose={() => setSelectedRemovalId(null)}
    className="m-auto w-[min(92vw,28rem)] rounded-2xl border border-slate-200 p-6 shadow-2xl backdrop:bg-slate-950/50">
    <h2 id="guest-remove-title" className="text-xl font-bold text-[#19285f]">Remove this file?</h2>
    <p id="guest-remove-description" className="mt-3 text-sm text-slate-700">The file will be removed from this order. You can upload another file afterward.</p>
    <div className="mt-6 flex flex-wrap justify-end gap-3">
      <button type="button" onClick={() => removalDialog.current?.close()} className="min-h-11 rounded-lg border border-slate-300 px-4 font-semibold focus-visible:ring-2 focus-visible:ring-blue-600">Keep file</button>
      <button type="button" disabled={!selectedRemovalId} onClick={() => selectedRemovalId && void removeFile(selectedRemovalId)}
        className="min-h-11 rounded-lg bg-red-700 px-4 font-semibold text-white focus-visible:ring-2 focus-visible:ring-red-600 disabled:opacity-50">Remove file</button>
    </div>
  </dialog>
    {analysisBusy || analysisState === 'queued' || analysisState === 'processing' ?
      <OrderProcessingStatus className="mt-6 justify-center" indicator="spinner" label={analysisState === 'processing' ? 'Analysis in progress' : 'Starting analysis'} /> : null}
     {unified && recoveryExhausted && <p role="status" className="mt-2 text-xs text-orange-700">Analysis is taking longer than expected. Refresh to check its status or contact staff.</p>}
    <div className="mx-auto mt-6 flex w-full flex-col items-center gap-3 sm:w-[70%]">
      {(!unified || ((messageTone !== 'info' || recoveryExhausted) && analysisState !== 'completed')) && ['bw_print', 'colored_print', 'book_binding'].includes(serviceCode) ? analysisState === 'completed' ? (
        <button type="button" onClick={() => router.replace(`/guest/order/draft/${context.submission_id}/analysis`)} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">View document analysis</button>
      ) : (
        <button type="button" onClick={() => void proceedToAnalysis()} disabled={busy || analysisBusy || removalBlocks || !canProceedToAnalysis || analysisState === 'queued' || analysisState === 'processing' || analysisState === 'failed'} aria-busy={analysisBusy || analysisState === 'queued' || analysisState === 'processing'} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">
          {unified ? 'Retry analysis' : 'Proceed to Analysis'}
        </button>
      ) : !unified && photoReady ? <Link href={`/guest/order/draft/${context.submission_id}/configuration`}
        aria-disabled={busy || analysisBusy || removalBlocks} tabIndex={busy || analysisBusy || removalBlocks ? -1 : 0}
        onClick={(event) => { if (busy || analysisBusy || removalBlocks) event.preventDefault() }}
        className={`flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 ${busy || analysisBusy ? 'pointer-events-none opacity-60' : ''}`}>Configure Photo Print</Link> : null}
      {cancelAction}
    </div>
  </>
}
