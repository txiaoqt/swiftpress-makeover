'use client'

import Link from '@/web/link'
import { useCallback, useEffect, useState } from 'react'

export function PrintReportControl({ returnUrl, title }: { returnUrl: string; title: string }) {
  const [printError, setPrintError] = useState(false)
  const openPrint = useCallback(() => {
    try {
      if (typeof window.print !== 'function') throw new Error('Print unavailable')
      window.print()
      setPrintError(false)
    } catch {
      setPrintError(true)
    }
  }, [])
  useEffect(() => {
    document.title = title
    const timer = window.setTimeout(openPrint, 250)
    return () => window.clearTimeout(timer)
  }, [title, openPrint])

  return <div className="staff-print-control mb-6 flex flex-col gap-4 rounded-xl border border-slate-300 bg-white p-4 sm:flex-row sm:items-center sm:justify-between">
    <p className="text-sm text-slate-600">Use the browser print dialog and choose <strong>Save as PDF</strong>. For a clean formal PDF, turn off <strong>Headers and footers</strong> in the browser print dialog.</p>
    <div className="flex flex-wrap items-center gap-3"><Link href={returnUrl} className="inline-flex min-h-11 items-center justify-center rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">← Back to Reports</Link><button type="button" onClick={openPrint} className="min-h-11 shrink-0 rounded-lg bg-[#315fdc] px-5 font-bold text-white">Print / Save as PDF</button></div>
    {printError ? <p role="alert" className="text-sm font-semibold text-red-700">The print dialog could not open. Use your browser’s Print command to save this report as a PDF.</p> : null}
  </div>
}
