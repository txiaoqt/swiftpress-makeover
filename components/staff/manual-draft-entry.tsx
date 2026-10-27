'use client'

import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { useEffect, useRef, useState, useTransition } from 'react'

import { createManualDraftAction, readManualDraftWorkspaceAction } from '../../app/staff/orders/create-manual/actions'
import type { ManualDraftWorkspace, ManualService } from '../../lib/staff/manual-drafts'

const choices: { code: ManualService; label: string }[] = [
  { code: 'bw_print', label: 'B&W Print' },
  { code: 'colored_print', label: 'Colored Print' },
  { code: 'book_binding', label: 'Book Binding' },
  { code: 'photo_print', label: 'Photo Print' },
]

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export function ManualDraftEntry({ available, drafts, nextCursor, branchId }: ManualDraftWorkspace & { branchId: string }) {
  const router = useRouter()
  const [service, setService] = useState<ManualService>('bw_print')
  const [message, setMessage] = useState('')
  const [pending, startTransition] = useTransition()
  const creating = useRef(false), refreshing = useRef(false)
  const [listRead, setListRead] = useState({ source: drafts, cursor: nextCursor, value: { available, drafts, nextCursor } })
  const [syncError, setSyncError] = useState('')
  const current = listRead.source === drafts && listRead.cursor === nextCursor ? listRead.value : { available, drafts, nextCursor }

  useEffect(() => {
    let disposed = false, lastStarted = 0
    const route = window.location.pathname + window.location.search
    async function refreshList() {
      if (disposed || !available || creating.current || refreshing.current || document.visibilityState !== 'visible'
        || window.location.pathname !== '/staff/orders/create-manual'
        || window.location.pathname + window.location.search !== route || Date.now() - lastStarted < 1000) return
      refreshing.current = true
      lastStarted = Date.now()
      const query = new URLSearchParams(window.location.search)
      try {
        const result = await readManualDraftWorkspaceAction(query.get('before_at'), query.get('before_id'))
        if (disposed || creating.current || window.location.pathname + window.location.search !== route) return
        if (result.ok) {
          setListRead({ source: drafts, cursor: nextCursor, value: result.workspace })
          setSyncError('')
        } else setSyncError(result.message)
      } catch {
        if (!disposed && !creating.current && window.location.pathname + window.location.search === route) setSyncError('The draft list could not be updated. Your saved drafts have been kept.')
      } finally { refreshing.current = false }
    }
    const refresh = () => { void refreshList() }
    // Entry/return reconciliation supplements the existing MR-05 branch listener.
    // No timer, polling loop, new channel, or router refresh competes with navigation.
    refresh()
    window.addEventListener('focus', refresh)
    window.addEventListener('pageshow', refresh)
    document.addEventListener('visibilitychange', refresh)
    return () => {
      disposed = true
      window.removeEventListener('focus', refresh)
      window.removeEventListener('pageshow', refresh)
      document.removeEventListener('visibilitychange', refresh)
    }
  }, [available, branchId, drafts, nextCursor])

  function submit() {
    if (pending || creating.current || !current.available) return
    // A pending request survives refresh and lost responses. It is kept until
    // the protected creation RPC and detail reader identify the same outcome.
    const key = `swiftpress:manual-creation:${branchId}:${service}`
    let requestId: string
    try {
      const saved = window.localStorage.getItem(key)
      if (saved && !uuid.test(saved)) throw new Error('Stored creation request is invalid.')
      requestId = saved ?? crypto.randomUUID()
      window.localStorage.setItem(key, requestId)
    } catch {
      setMessage('Secure draft recovery is unavailable in this browser. Enable local storage before creating a draft.')
      return
    }
    setMessage('')
    creating.current = true
    startTransition(async () => {
      let navigating = false
      try {
        const result = await createManualDraftAction(service, requestId)
        if (result.ok) {
          try { window.localStorage.removeItem(key) } catch { /* the durable database identity remains available */ }
          router.push(`/staff/orders/create-manual/${result.id}`)
          navigating = true
        } else {
          setMessage(result.message)
        }
      } finally { if (!navigating) creating.current = false }
    })
  }

  const next = current.nextCursor ? `/staff/orders/create-manual?before_at=${encodeURIComponent(current.nextCursor.createdAt)}&before_id=${encodeURIComponent(current.nextCursor.id)}` : null

  return <section aria-labelledby="manual-draft-entry-title" className="mt-6 rounded-xl border border-slate-200 bg-white p-5">
    <h2 id="manual-draft-entry-title" className="text-xl font-bold text-[#19285f]">Active Manual drafts</h2>
    {!current.available ? <p role="status" className="mt-3 text-sm text-amber-900">Protected Manual draft continuity is not installed. Creating drafts is unavailable.</p> : <>
      <p className="mt-3 text-sm text-slate-600">Active drafts remain available to the currently authorized Branch Admin for this branch after refresh or staff reassignment. Creation does not upload files, lock a quote, collect payment or enter the queue.</p>
      <ul className="mt-4 space-y-2" aria-label="Active Manual drafts">
        {current.drafts.map(draft => <li key={draft.id}>
          <Link href={`/staff/orders/create-manual/${draft.id}`} title={`Open draft ${draft.id}`} className="group flex min-h-24 w-full items-center justify-between gap-4 rounded-xl border border-slate-200 bg-white p-4 text-sm transition-colors hover:border-blue-300 hover:bg-blue-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 sm:p-5">
            <div className="min-w-0 space-y-2">
              <div className="flex flex-wrap items-center gap-2"><span className="text-base font-bold text-[#19285f]">{choices.find(choice => choice.code === draft.serviceCode)?.label}</span><span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-semibold capitalize text-slate-700">{draft.status.replaceAll('_', ' ')}</span></div>
              <time dateTime={draft.createdAt} className="block text-slate-500">Created {new Date(draft.createdAt).toLocaleString()}</time>
              <span className="block font-mono text-xs text-slate-500">Draft {draft.id.slice(0,8)}…{draft.id.slice(-4)}</span>
            </div>
            <svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.75" className="size-5 shrink-0 text-slate-400 group-hover:text-blue-700"><path d="m7 4 6 6-6 6" strokeLinecap="round" strokeLinejoin="round"/></svg>
          </Link>
        </li>)}
      </ul>
      {current.drafts.length === 0 && <p className="mt-4 text-sm text-slate-600">No active Manual drafts on this page.</p>}
      {next && <nav aria-label="Manual draft pages" className="mt-4"><Link href={next} className="inline-flex min-h-11 items-center rounded-lg border border-slate-300 px-4 text-sm font-semibold text-blue-700 focus-visible:ring-2 focus-visible:ring-blue-700">Older drafts</Link></nav>}
      <div className="mt-5 flex flex-wrap items-end gap-3">
        <label className="text-sm font-semibold text-slate-700">Service
          <select value={service} onChange={event => { setService(event.target.value as ManualService); setMessage('') }}
            className="mt-1 block min-h-11 appearance-none rounded-lg border border-slate-300 pl-3 pr-8 focus-visible:ring-2 focus-visible:ring-blue-700" style={{ backgroundImage: "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20' fill='none' stroke='%2364758b' stroke-width='1.75' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='m5 7 5 5 5-5'/%3E%3C/svg%3E\")", backgroundPosition: 'right 0.75rem center', backgroundRepeat: 'no-repeat', backgroundSize: '1rem' }}>
            {choices.map(choice => <option key={choice.code} value={choice.code}>{choice.label}</option>)}
          </select>
        </label>
        <button type="button" onClick={submit} disabled={pending} className="min-h-11 rounded-lg bg-[#315fdc] px-4 py-2 font-bold text-white focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50">
          {pending ? 'Creating…' : 'Create Manual Order'}
        </button>
      </div>
    </>}
    {syncError && <p role="status" className="mt-3 text-sm text-amber-900">{syncError}</p>}
    {message && <p role="status" className="mt-4 text-sm text-slate-700">{message}</p>}
  </section>
}
