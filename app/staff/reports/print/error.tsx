'use client'

import Link from '@/web/link'

export default function ReportPrintError() {
  return <main className="mx-auto max-w-2xl px-4 py-10" role="alert">
    <h1 className="text-2xl font-bold text-[#19285f]">Report unavailable</h1>
    <p className="mt-3 text-slate-700">The report could not be prepared. Return to Reports and try again.</p>
    <Link href="/staff/reports" className="mt-5 inline-block font-semibold text-teal-700 underline">Back to Reports</Link>
  </main>
}
