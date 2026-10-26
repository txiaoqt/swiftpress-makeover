'use client'

import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'

import { createManualDraftAction } from '../../app/staff/orders/create-manual/actions'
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

  function submit() {
    if (pending || !available) return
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
    startTransition(async () => {
      const result = await createManualDraftAction(service, requestId)
      if (result.ok) {
        try { window.localStorage.removeItem(key) } catch { /* the durable database identity remains available */ }
        router.push(`/staff/orders/create-manual/${result.id}`)
      } else {
        setMessage(result.message)
      }
    })
  }

  const next = nextCursor ? `/staff/orders/create-manual?before_at=${encodeURIComponent(nextCursor.createdAt)}&before_id=${encodeURIComponent(nextCursor.id)}` : null

  return <section aria-labelledby="manual-draft-entry-title" className="mt-6 rounded-xl border border-slate-200 bg-white p-5">
    <h2 id="manual-draft-entry-title" className="text-xl font-bold text-[#19285f]">Active Manual drafts</h2>
    {!available ? <p role="status" className="mt-3 text-sm text-amber-900">Protected Manual draft continuity is not installed. Creating drafts is unavailable.</p> : <>
      <p className="mt-3 text-sm text-slate-600">Active drafts remain available to the currently authorized Branch Admin for this branch after refresh or staff reassignment. Creation does not upload files, lock a quote, collect payment or enter the queue.</p>
      <ul className="mt-4 space-y-2" aria-label="Active Manual drafts">
        {drafts.map(draft => <li key={draft.id} className="rounded-lg border border-slate-200 p-3 text-sm">
          <Link href={`/staff/orders/create-manual/${draft.id}`} className="font-semibold text-blue-700 underline-offset-2 hover:underline focus-visible:ring-2 focus-visible:ring-blue-700">{choices.find(choice => choice.code === draft.serviceCode)?.label} · {draft.status.replaceAll('_', ' ')}</Link>
          <span className="ml-2 break-all text-slate-600">{draft.id}</span>
          <span className="block text-slate-500">Created {new Date(draft.createdAt).toLocaleString()}</span>
        </li>)}
      </ul>
      {drafts.length === 0 && <p className="mt-4 text-sm text-slate-600">No active Manual drafts on this page.</p>}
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
    {message && <p role="status" className="mt-4 text-sm text-slate-700">{message}</p>}
  </section>
}
