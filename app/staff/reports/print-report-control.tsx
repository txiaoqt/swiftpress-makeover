'use client'

import { useEffect } from 'react'

export function PrintReportControl({ title }: { title: string }) {
  useEffect(() => {
    document.title = title
    const timer = window.setTimeout(() => window.print(), 250)
    return () => window.clearTimeout(timer)
  }, [title])

  return <div className="staff-print-control mb-6 flex items-center justify-between gap-4 rounded-xl border border-slate-300 bg-white p-4">
    <p className="text-sm text-slate-600">Use the browser print dialog and choose <strong>Save as PDF</strong>. For a clean formal PDF, turn off <strong>Headers and footers</strong> in the browser print dialog.</p>
    <button type="button" onClick={() => window.print()} className="min-h-11 shrink-0 rounded-lg bg-[#315fdc] px-5 font-bold text-white">Print / Save as PDF</button>
  </div>
}
