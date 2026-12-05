'use client'

import { useRef, useState, type ChangeEvent, type FormEvent } from 'react'
import { useRouter } from 'next/navigation'
import { StatusNotice, type StatusNoticeTone } from '@/components/ui/status-notice'

import { createClient } from '../../../lib/supabase/client'

type UploadPhase = 'idle' | 'uploading' | 'validating'
type AuthorizedUpload = { status: 'ready'; path: string; token: string; intent: string }
type FinalizeResult = { status: 'success' | 'error' | 'retryable'; message?: string }

const maximumBytes = 104_857_600
const mimeByExtension: Record<string, string> = {
  pdf: 'application/pdf', png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg',
}

function fileError(file: File | null) {
  if (!file) return 'Choose a revision file.'
  const extension = file.name.split('.').at(-1)?.toLowerCase() ?? ''
  if (!mimeByExtension[extension] || mimeByExtension[extension] !== file.type) {
    return 'Choose a PDF, PNG, JPG, or JPEG file whose format matches its extension.'
  }
  if (!Number.isSafeInteger(file.size) || file.size < 1 || file.size > maximumBytes) {
    return 'Choose a nonempty revision file no larger than 100 MiB.'
  }
  return null
}

function formatSize(bytes: number) {
  return `${(bytes / 1_048_576).toFixed(1)} MiB`
}

async function jsonResponse(response: Response): Promise<Record<string, unknown> | null> {
  try {
    const value: unknown = await response.json()
    return typeof value === 'object' && value !== null && !Array.isArray(value)
      ? value as Record<string, unknown> : null
  } catch { return null }
}

export function TarpaulinRevisionUpload({ orderId, expectedVersion }: { orderId: string; expectedVersion: number }) {
  const router = useRouter()
  const inputRef = useRef<HTMLInputElement>(null)
  const inFlight = useRef(false)
  const retryIntent = useRef<string | null>(null)
  const [file, setFile] = useState<File | null>(null)
  const [phase, setPhase] = useState<UploadPhase>('idle')
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<StatusNoticeTone>('error')
  const [retryPending, setRetryPending] = useState(false)
  const inputId = `tarpaulin-revision-${orderId}`
  const validationError = fileError(file)

  function chooseFile(event: ChangeEvent<HTMLInputElement>) {
    const selected = event.target.files?.length === 1 ? event.target.files[0] : null
    setFile(selected)
    retryIntent.current = null
    setRetryPending(false)
    setMessageTone('error')
    setMessage(selected ? fileError(selected) ?? '' : '')
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (inFlight.current || validationError || !file) return
    inFlight.current = true
    setMessage('')
    try {
      let intent = retryIntent.current
      if (!intent) {
        setPhase('uploading')
        const authorize = await fetch(`/api/staff/tarpaulin/${orderId}/revision-upload/authorize`, {
          method: 'POST', headers: { 'Content-Type': 'application/json' }, signal: AbortSignal.timeout(15_000),
          body: JSON.stringify({ expected_version: expectedVersion, file_name: file.name,
            mime_type: file.type, size_bytes: file.size }),
        })
        const authorization = await jsonResponse(authorize)
        if (!authorize.ok || authorization?.status !== 'ready' ||
          typeof authorization.path !== 'string' || typeof authorization.token !== 'string' ||
          typeof authorization.intent !== 'string') {
          setMessageTone(authorize.status >= 500 ? 'warning' : 'error')
          setMessage(typeof authorization?.message === 'string' ? authorization.message : 'The private upload could not be prepared. Please try again.')
          return
        }
        const upload = authorization as AuthorizedUpload
        const storage = createClient().storage.from('order-files')
        const uploaded = await storage.uploadToSignedUrl(upload.path, upload.token, file, { contentType: file.type })
        if (uploaded.error) {
          setMessageTone('warning')
          setMessage('The private revision upload could not be confirmed. Please try again.')
          return
        }
        intent = upload.intent
        retryIntent.current = intent
        setRetryPending(true)
      }
      setPhase('validating')
      const finalize = await fetch(`/api/staff/tarpaulin/${orderId}/revision-upload/finalize`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, signal: AbortSignal.timeout(105_000),
        body: JSON.stringify({ intent }),
      })
      const response = await jsonResponse(finalize) as FinalizeResult | null
      if (finalize.ok && response?.status === 'success') {
        retryIntent.current = null
        setRetryPending(false)
        setFile(null)
        if (inputRef.current) inputRef.current.value = ''
        setMessageTone('success')
        setMessage('Revision uploaded for customer review.')
        router.refresh()
        return
      }
      if (response?.status === 'error') {
        retryIntent.current = null
        setRetryPending(false)
      }
      setMessageTone(response?.status === 'error' ? 'error' : 'warning')
      setMessage(typeof response?.message === 'string' ? response.message : 'Revision validation is still pending. Please try again.')
    } catch {
      setMessageTone('warning')
      setMessage('Revision validation is temporarily unavailable. Please try again.')
    } finally {
      inFlight.current = false
      setPhase('idle')
    }
  }

  return <form onSubmit={submit} className="mt-5 space-y-4">
    <div>
      <label htmlFor={inputId} className="block text-sm font-semibold text-slate-900">Revision file</label>
      <p id={`${inputId}-help`} className="mt-1 text-sm text-slate-600">PDF, PNG, JPG, or JPEG · Maximum <strong>50 MB</strong></p>
      <input ref={inputRef} id={inputId} type="file" accept=".pdf,.png,.jpg,.jpeg,application/pdf,image/png,image/jpeg" onChange={chooseFile} disabled={phase !== 'idle'} aria-describedby={`${inputId}-help`} className="sr-only" />
      <label htmlFor={inputId} className="mt-3 inline-flex min-h-11 cursor-pointer items-center rounded-lg border border-blue-300 bg-white px-4 text-sm font-semibold text-[#315fdc] hover:bg-blue-50 focus-within:ring-2 focus-within:ring-[#315fdc]">Choose file</label>
      {file ? <p className="mt-2 break-all text-sm text-slate-700">{file.name} · {formatSize(file.size)}</p> : <p className="mt-2 text-sm text-slate-500">No file selected</p>}
    </div>
    {message ? <StatusNotice tone={messageTone}>{message}</StatusNotice> : null}
    <button type="submit" disabled={!file || !!validationError || phase !== 'idle'} aria-busy={phase !== 'idle'} className="min-h-11 rounded-lg bg-[#315fdc] px-5 text-sm font-semibold text-white hover:bg-[#254dc0] disabled:cursor-not-allowed disabled:opacity-50">
      {phase === 'uploading' ? 'Uploading…' : phase === 'validating' ? 'Validating…' : retryPending ? 'Retry Validation' : expectedVersion > 0 ? 'Upload Replacement' : 'Upload Revision'}
    </button>
  </form>
}
