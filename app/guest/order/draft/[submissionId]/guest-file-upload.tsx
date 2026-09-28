'use client'

import { useEffect, useRef, useState, type ReactNode } from 'react'
import { useRouter } from 'next/navigation'

import { createClient } from '../../../../../lib/supabase/client'
import {
  createGuestAnalysisObserver,
  type GuestAnalysisObservationState,
  type GuestAnalysisStatusResponse,
} from '../../../../../lib/guest/guest-analysis-observation'
import { guestDisplayLabel, readGuestJson, safeGuestMessage } from '../../../../../lib/guest/presentation'
import {
  checkGuestAnalysisServiceReadiness,
  proceedToGuestAnalysis,
} from './analysis-actions'

type UploadContext = {
  submission_id: string
  maximum_file_size_bytes: number
  allowed_extensions: string[]
  allowed_mime_types: string[]
  can_upload_more: boolean
  files: Array<{ id: string; original_file_name: string; validation_status: string }>
}

const pendingCheckingMessage = 'Your file is still being checked. We will retry, or you can retry manually.'

export function GuestFileUpload({
  context,
  serviceCode,
  canProceedToAnalysis,
  primaryAction,
  cancelAction,
}: {
  context: UploadContext
  serviceCode: string
  canProceedToAnalysis: boolean
  primaryAction?: ReactNode
  cancelAction: ReactNode
}) {
  const router = useRouter()
  const input = useRef<HTMLInputElement>(null)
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
        const response = await fetch('/guest/api/uploads/process', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ submissionId: context.submission_id, fileId: id }), signal: controller.signal })
        const result = await readGuestJson(response)
        if (!controller.signal.aborted) {
          setMessage(safeGuestMessage(result.message, 'Checking is temporarily unavailable. Use Retry checking.'))
          setMessageTone(!response.ok || result.status === 'invalid' || result.status === 'unavailable' ? 'error' : result.status === 'pending' ? 'warning' : 'info')
          if (!response.ok || result.status === 'valid' || result.status === 'invalid') attempts.current.set(id, 5)
          router.refresh()
        }
      } catch { if (!controller.signal.aborted) { setMessage('Checking is temporarily unavailable. Use Retry checking.'); setMessageTone('error') } }
      finally { processing.current = false; if (!controller.signal.aborted) { setProcessingFileId(null); timer = setTimeout(retryNext, 5000) } }
    }
    timer = setTimeout(retryNext, 3000)
    return () => { controller.abort(); clearTimeout(timer) }
  }, [pendingIds, busy, context.submission_id, router])

  useEffect(() => {
    if (!['bw_print', 'colored_print', 'book_binding'].includes(serviceCode)) return
    const observer = createGuestAnalysisObserver({
      initiallyObservedActive: observeAsActive.current,
      readStatus: async (signal) => {
        const response = await fetch(
          `/guest/api/order/draft/${context.submission_id}/analysis-status`,
          { cache: 'no-store', signal },
        )
        const body = await readGuestJson(response)
        if (response.status === 401 || body.state === 'expired') return { state: 'expired' }
        const state = body.state
        if (state !== 'idle' && state !== 'queued' && state !== 'processing' && state !== 'completed' && state !== 'failed') {
          throw new Error('Invalid analysis status response.')
        }
        return { state } as GuestAnalysisStatusResponse
      },
      onState: (state) => {
        setAnalysisState(state)
        if (state === 'queued' || state === 'processing') observeAsActive.current = true
        if (state === 'failed') {
          setAnalysisBusy(false)
          setMessage('Analysis could not be completed. Please ask SwiftPress staff for assistance.')
          setMessageTone('error')
        }
      },
      onCompleted: () => {
        router.replace(`/guest/order/draft/${context.submission_id}/analysis`)
      },
      onExpired: () => router.replace('/guest/session-ended'),
    })
    observer.start()
    return () => observer.stop()
  }, [analysisCycle, canProceedToAnalysis, context.submission_id, router, serviceCode])

  async function proceedToAnalysis() {
    if (analysisBusy || !canProceedToAnalysis) return
    setAnalysisBusy(true)
    setMessage('')
    setMessageTone('info')
    const deadline = Date.now() + 90_000
    try {
      while (true) {
        const readiness = await checkGuestAnalysisServiceReadiness()
        if (readiness.status === 'expired') {
          router.replace('/guest/session-ended')
          return
        }
        if (readiness.status === 'ready') break
        if (readiness.status === 'unavailable' || Date.now() >= deadline) {
          setMessage('Document analysis is temporarily unavailable. Please try again shortly.')
          setMessageTone('error')
          setAnalysisBusy(false)
          return
        }
        await new Promise((resolve) => window.setTimeout(resolve, 4000))
      }
      const result = await proceedToGuestAnalysis(context.submission_id)
      if (result.status === 'expired') {
        router.replace('/guest/session-ended')
        return
      }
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
      setAnalysisState('queued')
      setMessage('')
      setMessageTone('info')
      setAnalysisBusy(false)
      setAnalysisCycle((cycle) => cycle + 1)
    } catch {
      setMessage('Document analysis is temporarily unavailable. Please try again shortly.')
      setMessageTone('error')
      setAnalysisBusy(false)
    }
  }

  async function retry(fileId: string) {
    if (busy || processing.current) return
    setBusy(true)
    try {
      const response = await fetch('/guest/api/uploads/process', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ submissionId: context.submission_id, fileId }) })
      const result = await readGuestJson(response)
      setMessage(safeGuestMessage(result.message, 'Checking is temporarily unavailable. Please retry.'))
      setMessageTone(!response.ok || result.status === 'invalid' || result.status === 'unavailable' ? 'error' : result.status === 'pending' ? 'warning' : 'info')
      router.refresh()
    } catch { setMessage('Checking is temporarily unavailable. Please retry.'); setMessageTone('error') }
    finally { setBusy(false) }
  }
  const accept = [...context.allowed_extensions.map((value) => `.${value}`), ...context.allowed_mime_types].join(',')

  async function choose(file: File | undefined) {
    if (!file || busy || processing.current) return
    const extension = file.name.includes('.') ? file.name.split('.').pop()?.toLowerCase() ?? '' : ''
    if (!context.allowed_extensions.includes(extension) || !context.allowed_mime_types.includes(file.type) || file.size <= 0 || file.size > context.maximum_file_size_bytes) {
      setMessage('Choose a supported file within this service’s size limit.'); setMessageTone('error'); if (input.current) input.current.value = ''; return
    }
    setBusy(true); setMessage('Preparing a secure upload…'); setMessageTone('info')
    try {
      const authorization = await fetch('/guest/api/uploads/authorize', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ submissionId: context.submission_id }) })
      const authorized = await readGuestJson(authorization)
      if (!authorization.ok || typeof authorized.path !== 'string' || typeof authorized.token !== 'string') throw new Error(safeGuestMessage(authorized.message, 'Secure upload is unavailable. Please refresh and retry.'))
      setMessage('Uploading your file securely…'); setMessageTone('info')
      const { error: uploadError } = await createClient().storage.from('order-files').uploadToSignedUrl(authorized.path, authorized.token, file, { contentType: file.type })
      if (uploadError) throw new Error('The upload did not complete. Please try again.')
      setMessage('Adding the file to your Guest order…'); setMessageTone('info')
      const registration = await fetch('/guest/api/uploads/register', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ path: authorized.path, originalFileName: file.name }) })
      const registered = await readGuestJson(registration)
      if (!registration.ok) throw new Error(safeGuestMessage(registered.message, 'The file could not be added. Please refresh before retrying.'))
      setMessage('File uploaded.'); setMessageTone('info'); router.refresh()
    } catch (error) { setMessage(safeGuestMessage(error instanceof Error ? error.message : null, 'The upload did not complete. Please refresh and retry.')); setMessageTone('error') }
    finally { setBusy(false); if (input.current) input.current.value = '' }
  }

  return <>
  <section className="mt-8 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7" aria-labelledby="guest-upload-heading">
    <h2 id="guest-upload-heading" className="text-2xl font-bold text-[#19285f]">Upload files</h2>
    {context.can_upload_more ? <div onDragOver={event => event.preventDefault()} onDrop={event => { event.preventDefault(); void choose(event.dataTransfer.files[0]) }} className="mt-5 rounded-xl border-2 border-dashed border-[#b9c4e7] bg-[#edf0ff] p-6 text-center transition hover:border-blue-500 focus-within:ring-2 focus-within:ring-blue-600 sm:p-8">
      <span aria-hidden="true" className="mx-auto flex size-16 items-center justify-center rounded-full bg-[#c5d2ff] text-[#315fdc]">{busy ? <span className="size-7 animate-spin rounded-full border-2 border-blue-200 border-t-blue-600" /> : <svg viewBox="0 0 24 24" className="size-8" fill="none" stroke="currentColor" strokeWidth="1.5"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6M12 18v-7m-3 3 3-3 3 3"/></svg>}</span>
      <p className="mt-4 font-semibold text-[#19285f]">{busy ? 'Working…' : 'Drag and drop your file here'}</p>
      <p className="mt-2 text-sm text-slate-600">{context.allowed_extensions.map(value => value.toUpperCase()).join(', ')} · Up to 50 MB</p>
      <label className="mt-4 inline-block cursor-pointer rounded-lg bg-[#4774f6] px-5 py-3 font-semibold text-white transition hover:bg-[#315fdc]"><input ref={input} type="file" accept={accept} disabled={busy} onChange={event => void choose(event.target.files?.[0])} className="sr-only" />Choose file</label>
    </div> : null}
    {message ? message === pendingCheckingMessage ? (
      <div role="status" className="mt-4 flex items-center gap-3 rounded-xl border border-amber-200 bg-amber-50 px-4 py-3.5 text-left">
        <span aria-hidden="true" className="grid size-9 shrink-0 place-items-center rounded-full bg-amber-100 text-amber-700">
          <svg viewBox="0 0 24 24" fill="none" className="size-5" stroke="currentColor" strokeWidth="1.8">
            <circle cx="12" cy="12" r="8.5" />
            <path d="M12 7.5v5l3 1.75" strokeLinecap="round" strokeLinejoin="round" />
          </svg>
        </span>
        <div className="min-w-0">
          <p className="font-semibold text-amber-950">Checking your file</p>
          <p className="mt-0.5 text-sm leading-6 text-amber-900">SwiftPress is verifying your file. This may take a moment. You can retry manually if needed.</p>
        </div>
      </div>
    ) : <p role={messageTone === 'error' ? 'alert' : 'status'} className={`mt-4 rounded-xl border p-4 text-sm ${messageTone === 'error' ? 'border-red-200 bg-red-50 text-red-900' : messageTone === 'warning' ? 'border-amber-200 bg-amber-50 text-amber-950' : 'border-blue-200 bg-blue-50 text-blue-950'}`}>{message}</p> : null}
    <div className="mt-8 border-t border-slate-200 pt-7"><h2 className="text-2xl font-bold text-[#19285f]">Current Files</h2><p className="mt-2 text-sm text-slate-600">SwiftPress checks uploaded files automatically.</p>
      {context.files.length ? <ul className="mt-4 space-y-3">{context.files.map(file => <li key={file.id} className="flex flex-col gap-3 rounded-xl border border-slate-200 bg-slate-50 p-4 sm:flex-row sm:items-center sm:justify-between"><span className="min-w-0 break-words font-semibold text-[#19285f]">{file.original_file_name}</span><div className="flex shrink-0 flex-wrap items-center gap-3"><span className={`rounded-full px-3 py-1 text-sm font-semibold ${file.validation_status === 'valid' ? 'bg-emerald-100 text-emerald-800' : file.validation_status === 'invalid' ? 'bg-red-100 text-red-800' : 'bg-amber-100 text-amber-800'}`}>{guestDisplayLabel(file.validation_status)}</span>{file.validation_status === 'pending' ? <button type="button" disabled={busy || processingFileId === file.id} onClick={() => retry(file.id)} className="rounded px-2 py-1 text-sm font-semibold text-[#4774f6] underline outline-none focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">Retry checking</button> : null}</div></li>)}</ul> : <p className="mt-4 rounded-xl border border-slate-200 bg-slate-50 p-5 text-sm text-slate-600">No files uploaded yet.</p>}
    </div>
  </section>
    {analysisBusy || analysisState === 'queued' || analysisState === 'processing' ? (
      <div role="status" className="mx-auto mt-6 flex w-full items-center justify-center gap-3 rounded-xl border border-blue-200 bg-blue-50 p-4 text-sm font-semibold text-[#19285f] sm:w-[70%]">
        <span aria-hidden="true" className="h-5 w-5 animate-spin rounded-full border-2 border-blue-200 border-t-[#4774f6]" />
        {analysisState === 'processing' ? 'Analyzing your document...' : analysisState === 'queued' ? 'Document analysis is queued.' : 'Document analysis is starting...'}
      </div>
    ) : null}
    <div className="mx-auto mt-6 flex w-full flex-col items-center gap-3 sm:w-[70%]">
      {['bw_print', 'colored_print', 'book_binding'].includes(serviceCode) ? analysisState === 'completed' ? (
        <button type="button" onClick={() => router.replace(`/guest/order/draft/${context.submission_id}/analysis`)} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">View document analysis</button>
      ) : (
        <button type="button" onClick={() => void proceedToAnalysis()} disabled={analysisBusy || !canProceedToAnalysis || analysisState === 'queued' || analysisState === 'processing' || analysisState === 'failed'} aria-busy={analysisBusy || analysisState === 'queued' || analysisState === 'processing'} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">
          Proceed to Analysis
        </button>
      ) : primaryAction}
      {cancelAction}
    </div>
  </>
}
