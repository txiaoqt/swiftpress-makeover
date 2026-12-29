'use client'

import Link from '@/web/link'
import { useEffect } from 'react'

export function ReportPrintControl({ backHref, title }: { backHref: string; title: string }) {
  useEffect(() => { document.title = title; const timer = window.setTimeout(() => window.print(), 300); return () => window.clearTimeout(timer) }, [title])
  return <div className="staff-print-control flex flex-wrap gap-3 p-4">
    <button type="button" onClick={() => window.print()} className="min-h-11 rounded-lg bg-[#17365d] px-4 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Print / Save as PDF</button>
    <Link href={backHref} className="inline-flex min-h-11 items-center rounded-lg border border-slate-300 px-4 font-semibold text-[#17365d] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Back to Reports</Link>
  </div>
}
