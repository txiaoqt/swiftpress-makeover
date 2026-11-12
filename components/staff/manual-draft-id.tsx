'use client'

import { useState } from 'react'

export function ManualDraftId({ id }: { id: string }) {
  const [feedback, setFeedback] = useState('')
  async function copy() {
    try {
      await navigator.clipboard.writeText(id)
      setFeedback('Copied')
    } catch {
      setFeedback('Could not copy')
    }
  }
  return <span className="inline-flex flex-wrap items-center gap-2">
    <span className="font-mono text-sm font-semibold text-[#111C3C]" title={id}>#{id.slice(0, 8).toUpperCase()}</span>
    <button type="button" onClick={() => void copy()} aria-label="Copy full Draft Reference ID" title="Copy full Draft Reference ID" className="inline-flex min-h-9 items-center gap-1 rounded-lg border border-slate-200 px-2 text-xs font-semibold text-[#202D70] hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF]">
      <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className="size-4"><rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/></svg>
      Copy
    </button>
    <span role="status" aria-live="polite" className="text-xs text-[#009673]">{feedback}</span>
  </span>
}
