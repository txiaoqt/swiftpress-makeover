'use client'

import { useState, type FormEvent } from 'react'

import { reportSections } from '../../../lib/staff/selective-report-sections'

export function SelectiveExportControl({ from, to }: { from: string; to: string }) {
  const [error, setError] = useState('')
  function checkSelection(event: FormEvent<HTMLFormElement>) {
    const selected = new FormData(event.currentTarget).getAll('section')
    if (selected.length === 0) {
      event.preventDefault()
      setError('Select at least one report section to export.')
    } else setError('')
  }
  return <form action="/staff/reports/print" method="get" target="_blank" rel="noopener" onSubmit={checkSelection}
    aria-labelledby="selective-export-heading" className="mt-5 rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
    <h2 id="selective-export-heading" className="text-lg font-bold text-[#19285f]">Export selected sections</h2>
    <p className="mt-1 text-sm text-slate-600">Choose one or more sections for a single print-ready PDF. The full-report export remains available above.</p>
    <input type="hidden" name="mode" value="selected" />
    <input type="hidden" name="period" value="custom" />
    <input type="hidden" name="from" value={from} />
    <input type="hidden" name="to" value={to} />
    <fieldset className="mt-4"><legend className="font-semibold text-[#19285f]">Report sections</legend>
      <div className="mt-3 grid gap-2 sm:grid-cols-2 lg:grid-cols-3">{reportSections.map((section, index) =>
        <label key={section.id} className="flex min-h-11 cursor-pointer items-center gap-3 rounded-lg border border-slate-200 px-3 py-2 text-sm text-slate-700 hover:border-teal-400">
          <input type="checkbox" name="section" value={section.id} onChange={() => setError('')}
            className="size-4 accent-teal-700" />
          <span>{index + 1}. {section.title}</span>
        </label>)}</div>
    </fieldset>
    {error ? <p role="alert" className="mt-3 text-sm font-semibold text-red-700">{error}</p> : null}
    <button type="submit" className="mt-4 min-h-11 rounded-lg bg-[#315fdc] px-5 font-bold text-white hover:bg-[#2449b5]">Export Selected Sections</button>
  </form>
}
