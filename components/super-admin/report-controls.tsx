'use client'

import Link from 'next/link'
import { useState } from 'react'

import type { ReportPeriod, SuperAdminReport } from '../../lib/super-admin/reporting-and-export'

const control = 'min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-slate-900 outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const primaryButton = 'inline-flex min-h-11 items-center justify-center gap-2 whitespace-nowrap rounded-lg bg-teal-700 px-4 text-sm font-semibold text-white outline-none transition-colors hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2'
const secondaryButton = 'inline-flex min-h-11 items-center justify-center gap-2 whitespace-nowrap rounded-lg border border-slate-300 bg-slate-50 px-4 text-sm font-semibold text-[#17365d] outline-none transition-colors hover:border-slate-400 hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2'
const rangeButton = 'inline-flex min-h-11 items-center justify-center rounded-lg border border-teal-200 bg-teal-50 px-4 text-sm font-semibold text-teal-800 outline-none transition-colors hover:border-teal-300 hover:bg-teal-100 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2'

function Chevron() {
  return <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-3 flex items-center text-slate-500"><svg viewBox="0 0 20 20" fill="currentColor" className="size-4"><path fillRule="evenodd" d="M5.22 7.22a.75.75 0 0 1 1.06 0L10 10.94l3.72-3.72a.75.75 0 1 1 1.06 1.06l-4.25 4.25a.75.75 0 0 1-1.06 0L5.22 8.28a.75.75 0 0 1 0-1.06Z" clipRule="evenodd" /></svg></span>
}

function PrinterIcon() {
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 shrink-0 fill-none stroke-white stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M7 8V3h10v5M7 17H5a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"/><path d="M7 14h10v7H7zM17 11h.01"/></svg>
}

function DownloadIcon() {
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 shrink-0 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M12 3v12M7 10l5 5 5-5M4 21h16"/></svg>
}

const datasets = [
  ['daily-sales', 'Daily Sales'], ['service-performance', 'Service Performance'], ['branch-performance', 'Branch Performance'],
  ['inventory-status', 'Inventory Status'], ['inventory-movement', 'Inventory Movement'], ['queue-performance', 'Queue Performance'],
  ['tarpaulin-production', 'Tarpaulin Production'], ['customer-activity', 'Customer Activity'],
] as const

export function ReportControls({ report, period }: { report: Pick<SuperAdminReport, 'branches' | 'report'>; period: ReportPeriod }) {
  const scopeQuery = report.report.selected_branch_id ?? ''
  const [selectedPeriod, setSelectedPeriod] = useState<ReportPeriod['mode']>(period.mode)
  const periodQuery = new URLSearchParams({ period: period.mode })
  if (scopeQuery) periodQuery.set('branch', scopeQuery)
  if (period.mode === 'custom') { periodQuery.set('from', period.startDate); periodQuery.set('to', period.endDate) }

  return <section aria-label="Report controls" className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm sm:p-5"><div className="grid items-start gap-5 xl:grid-cols-[minmax(0,1fr)_minmax(35rem,1fr)]"><div><h2 className="text-lg font-bold text-[#17365d]">Report Filters</h2><form action="/super-admin/reports" className="mt-3 grid gap-3 md:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_auto] md:items-end"><label htmlFor="report-branch" className="text-sm font-semibold text-slate-700">Branch<span className="relative mt-1 block"><select id="report-branch" name="branch" defaultValue={scopeQuery} className={`${control} appearance-none pr-10`}><option value="">All branches</option>{report.branches.map(branch => <option key={branch.id} value={branch.id}>{branch.name} ({branch.is_active ? 'Active' : 'Inactive'})</option>)}</select><Chevron /></span></label><label htmlFor="report-period" className="text-sm font-semibold text-slate-700">Reporting Period<span className="relative mt-1 block"><select id="report-period" name="period" value={selectedPeriod} onChange={event => setSelectedPeriod(event.target.value as ReportPeriod['mode'])} className={`${control} appearance-none pr-10`}><option value="day">Current Day</option><option value="week">Current Week</option><option value="month">Current Calendar Month</option><option value="custom">Custom Date Range</option></select><Chevron /></span></label><input type="hidden" name="from" value={period.startDate}/><input type="hidden" name="to" value={period.endDate}/><button type="submit" className={primaryButton}>Apply Filters</button></form>
      {selectedPeriod === 'custom' ? <div className="mt-4 border-t border-slate-200 pt-3"><form action="/super-admin/reports" className="grid gap-3 sm:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_auto] sm:items-end"><input type="hidden" name="period" value="custom"/>{scopeQuery ? <input type="hidden" name="branch" value={scopeQuery}/> : null}<label htmlFor="report-from" className="text-sm font-semibold text-slate-700">From<input id="report-from" type="date" name="from" required defaultValue={period.mode === 'custom' ? period.startDate : ''} className={`${control} mt-1`} /></label><label htmlFor="report-to" className="text-sm font-semibold text-slate-700">To<input id="report-to" type="date" name="to" required defaultValue={period.mode === 'custom' ? period.endDate : ''} className={`${control} mt-1`} /></label><button type="submit" className={rangeButton}>Apply Range</button></form></div> : null}</div>
      <div className="border-t border-slate-200 pt-4 xl:border-l xl:border-t-0 xl:pl-5 xl:pt-0"><h2 className="text-lg font-bold text-[#17365d]">Export Report</h2><div className="mt-3 grid gap-3 sm:grid-cols-[auto_minmax(0,1fr)] sm:items-end"><div className="flex items-center gap-4"><Link href={`/super-admin/reports/print?${periodQuery}`} className={`${primaryButton} !text-white`}><PrinterIcon/>Print / Save as PDF</Link><span aria-hidden="true" className="hidden h-11 w-px shrink-0 bg-slate-200 sm:block"/></div><form action="/super-admin/reports/export" className="grid gap-3 sm:grid-cols-[minmax(10rem,1fr)_auto] sm:items-end"><input type="hidden" name="from" value={period.startDate}/><input type="hidden" name="to" value={period.endDate}/>{scopeQuery ? <input type="hidden" name="branch" value={scopeQuery}/> : null}<label htmlFor="report-dataset" className="text-sm font-semibold text-slate-700">Dataset<span className="relative mt-1 block"><select id="report-dataset" name="dataset" className={`${control} appearance-none pr-10`}>{datasets.map(([value, label]) => <option key={value} value={value}>{label}</option>)}</select><Chevron /></span></label><button type="submit" className={secondaryButton}><DownloadIcon/>Download CSV</button></form></div></div></div></section>
}
