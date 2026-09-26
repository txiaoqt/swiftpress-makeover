'use client'

import Link from 'next/link'
import { useEffect } from 'react'

export function PrintReportControl({ returnUrl, title }: { returnUrl: string; title: string }) {
  useEffect(() => {
    document.title = title
    const timer = window.setTimeout(() => window.print(), 250)
    return () => window.clearTimeout(timer)
  }, [title])

  return <div className="staff-print-control mb-6 flex flex-col gap-4 rounded-xl border border-slate-300 bg-white p-4 sm:flex-row sm:items-center sm:justify-between">
    <p className="text-sm text-slate-600">Use the browser print dialog and choose <strong>Save as PDF</strong>. For a clean formal PDF, turn off <strong>Headers and footers</strong> in the browser print dialog.</p>
    <div className="flex flex-wrap items-center gap-3"><Link href={returnUrl} className="inline-flex min-h-11 items-center justify-center rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">← Back to Reports</Link><button type="button" onClick={() => window.print()} className="min-h-11 shrink-0 rounded-lg bg-[#315fdc] px-5 font-bold text-white">Print / Save as PDF</button></div>
  </div>
}
