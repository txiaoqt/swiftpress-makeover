'use client'

import Link from '@/web/link'
import { useCallback, useEffect, useRef, useState } from 'react'

import type { ReportPeriod, SuperAdminReport } from '../../lib/super-admin/reporting-and-export'
import { superAdminReportCategories, type SuperAdminReportCategoryId } from '../../lib/super-admin/selective-report-sections'

const control = 'min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-slate-900 outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const primaryButton = 'inline-flex min-h-11 items-center justify-center gap-2 whitespace-nowrap rounded-lg bg-teal-700 px-4 text-sm font-semibold text-white outline-none transition-colors hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2'
const secondaryButton = 'inline-flex min-h-11 items-center justify-center gap-2 whitespace-nowrap rounded-lg border border-slate-300 bg-slate-50 px-4 text-sm font-semibold text-[#17365d] outline-none transition-colors hover:border-slate-400 hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2'
const utilityButton = 'inline-flex min-h-10 items-center justify-center gap-2 rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-[#17365d] shadow-sm outline-none transition-colors hover:border-slate-400 hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2'

function Chevron() {
  return <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-3 flex items-center text-slate-500"><svg viewBox="0 0 20 20" fill="currentColor" className="size-4"><path fillRule="evenodd" d="M5.22 7.22a.75.75 0 0 1 1.06 0L10 10.94l3.72-3.72a.75.75 0 1 1 1.06 1.06l-4.25 4.25a.75.75 0 0 1-1.06 0L5.22 8.28a.75.75 0 0 1 0-1.06Z" clipRule="evenodd" /></svg></span>
}

function FilterIcon() {
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-4 shrink-0 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="M4 5h16M7 12h10M10 19h4" /></svg>
}

function ExportIcon() {
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-4 shrink-0 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 3v12M7 10l5 5 5-5M4 21h16" /></svg>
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

type OpenPanel = 'filters' | 'export' | null

export function ReportControls({ report, period }: { report: Pick<SuperAdminReport, 'branches' | 'report'>; period: ReportPeriod }) {
  const scopeQuery = report.report.selected_branch_id ?? ''
  const [openPanel, setOpenPanel] = useState<OpenPanel>(null)
  const [draftBranch, setDraftBranch] = useState(scopeQuery)
  const [draftPeriod, setDraftPeriod] = useState<ReportPeriod['mode']>(period.mode)
  const [draftFrom, setDraftFrom] = useState(period.mode === 'custom' ? period.startDate : '')
  const [draftTo, setDraftTo] = useState(period.mode === 'custom' ? period.endDate : '')
  const [selectionError, setSelectionError] = useState('')
  const [selectedCategories, setSelectedCategories] = useState<SuperAdminReportCategoryId[]>(['full'])
  function toggleCategory(id: SuperAdminReportCategoryId) {
    setSelectedCategories(current => id === 'full' ? ['full'] : current.includes(id)
      ? current.filter(value => value !== id)
      : [...current.filter(value => value !== 'full'), id])
    setSelectionError('')
  }
  const controlsRef = useRef<HTMLDivElement>(null)
  const filtersButtonRef = useRef<HTMLButtonElement>(null)
  const exportButtonRef = useRef<HTMLButtonElement>(null)
  const periodQuery = new URLSearchParams({ period: period.mode })

  if (scopeQuery) periodQuery.set('branch', scopeQuery)
  if (period.mode === 'custom') { periodQuery.set('from', period.startDate); periodQuery.set('to', period.endDate) }

  const resetDraft = useCallback(() => {
    setDraftBranch(scopeQuery)
    setDraftPeriod(period.mode)
    setDraftFrom(period.mode === 'custom' ? period.startDate : '')
    setDraftTo(period.mode === 'custom' ? period.endDate : '')
  }, [period.endDate, period.mode, period.startDate, scopeQuery])

  const closePanel = useCallback((restoreFocus = false) => {
    setOpenPanel(current => {
      if (restoreFocus) {
        const button = current === 'filters' ? filtersButtonRef.current : exportButtonRef.current
        window.requestAnimationFrame(() => button?.focus())
      }
      return null
    })
    resetDraft()
  }, [resetDraft])

  useEffect(() => {
    if (!openPanel) return

    const handlePointerDown = (event: PointerEvent) => {
      if (!controlsRef.current?.contains(event.target as Node)) closePanel()
    }
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') closePanel(true)
    }

    document.addEventListener('pointerdown', handlePointerDown)
    document.addEventListener('keydown', handleKeyDown)
    return () => {
      document.removeEventListener('pointerdown', handlePointerDown)
      document.removeEventListener('keydown', handleKeyDown)
    }
  }, [closePanel, openPanel])

  function togglePanel(panel: Exclude<OpenPanel, null>) {
    if (openPanel === panel) {
      closePanel()
      return
    }
    if (panel === 'filters') resetDraft()
    setOpenPanel(panel)
  }

  return <div ref={controlsRef} aria-label="Report utilities" className="relative flex w-full flex-wrap gap-2 sm:w-auto sm:justify-end">
    <button ref={filtersButtonRef} type="button" aria-expanded={openPanel === 'filters'} aria-controls="report-filters-panel" onClick={() => togglePanel('filters')} className={utilityButton}><FilterIcon/>Filters</button>
    <button ref={exportButtonRef} type="button" aria-expanded={openPanel === 'export'} aria-controls="report-export-panel" onClick={() => togglePanel('export')} className={utilityButton}><ExportIcon/>Export</button>

    {openPanel === 'filters' ? <section id="report-filters-panel" aria-labelledby="report-filters-heading" className="absolute right-0 top-[calc(100%+0.5rem)] z-30 w-[min(28rem,calc(100vw-2rem))] rounded-xl border border-slate-200 bg-white p-4 text-left shadow-xl">
      <div className="mb-3"><h2 id="report-filters-heading" className="font-bold text-[#17365d]">Report Filters</h2><p className="mt-0.5 text-xs text-slate-500">Choose a scope and reporting period, then apply.</p></div>
      <form action="/super-admin/reports">
        <div className="grid gap-3 sm:grid-cols-2">
          <label htmlFor="report-branch" className="text-sm font-semibold text-slate-700">Branch<span className="relative mt-1 block"><select id="report-branch" name="branch" value={draftBranch} onChange={event => setDraftBranch(event.target.value)} className={`${control} appearance-none pr-10`}><option value="">All branches</option>{report.branches.map(branch => <option key={branch.id} value={branch.id}>{branch.name} ({branch.is_active ? 'Active' : 'Inactive'})</option>)}</select><Chevron /></span></label>
          <label htmlFor="report-period" className="text-sm font-semibold text-slate-700">Reporting Period<span className="relative mt-1 block"><select id="report-period" name="period" value={draftPeriod} onChange={event => setDraftPeriod(event.target.value as ReportPeriod['mode'])} className={`${control} appearance-none pr-10`}><option value="day">Today</option><option value="week">This Week</option><option value="month">This Month</option><option value="custom">Custom</option></select><Chevron /></span></label>
        </div>
        {draftPeriod === 'custom' ? <div className="mt-3 grid gap-3 border-t border-slate-200 pt-3 sm:grid-cols-2"><label htmlFor="report-from" className="text-sm font-semibold text-slate-700">From<input id="report-from" type="date" name="from" required value={draftFrom} onChange={event => setDraftFrom(event.target.value)} className={`${control} mt-1`} /></label><label htmlFor="report-to" className="text-sm font-semibold text-slate-700">To<input id="report-to" type="date" name="to" required value={draftTo} onChange={event => setDraftTo(event.target.value)} className={`${control} mt-1`} /></label></div> : null}
        <div className="mt-4 flex justify-end border-t border-slate-200 pt-3"><button type="submit" className={primaryButton}>Apply Filters</button></div>
      </form>
    </section> : null}

    {openPanel === 'export' ? <section id="report-export-panel" aria-labelledby="report-export-heading" className="absolute right-0 top-[calc(100%+0.5rem)] z-30 w-[min(30rem,calc(100vw-2rem))] rounded-xl border border-slate-200 bg-white p-4 text-left shadow-xl">
      <div className="mb-3"><h2 id="report-export-heading" className="font-bold text-[#17365d]">Export Report</h2><p className="mt-0.5 text-xs text-slate-500">Exports use the currently applied scope and period.</p></div>
      <div><p className="text-xs font-bold uppercase tracking-wide text-slate-500">Full Report</p><Link href={`/super-admin/reports/print?${periodQuery}`} className={`${primaryButton} mt-2 w-full !text-white`}><PrinterIcon/>Print / Save as PDF</Link></div>
      <form action="/super-admin/reports/print" method="get" target="_blank" rel="noopener" className="mt-4 border-t border-slate-200 pt-4"
        onSubmit={event => {
          if (new FormData(event.currentTarget).getAll('category').length === 0) {
            event.preventDefault()
            setSelectionError('Select at least one report category to print.')
          } else setSelectionError('')
        }}>
        <h3 id="super-admin-selective-heading" className="text-xs font-bold uppercase tracking-wide text-slate-500">Report Categories</h3>
        <p className="mt-1 text-xs text-slate-600">Uses the applied scope and period. Sales categories show order counts and collected-revenue summaries.</p>
        <input type="hidden" name="mode" value="categories"/>
        <input type="hidden" name="period" value={period.mode}/>
        {period.mode === 'custom' ? <><input type="hidden" name="from" value={period.startDate}/><input type="hidden" name="to" value={period.endDate}/></> : null}
        {scopeQuery ? <input type="hidden" name="branch" value={scopeQuery}/> : null}
        <fieldset className="mt-2"><legend className="sr-only">Report categories</legend>
          <div className="grid max-h-52 gap-1 overflow-y-auto sm:grid-cols-2">{superAdminReportCategories.map((category, index) =>
            <label key={category.id} className="flex min-h-10 cursor-pointer items-center gap-2 rounded-md px-2 text-xs text-slate-700 hover:bg-slate-50">
              <input type="checkbox" name="category" value={category.id} checked={selectedCategories.includes(category.id)} onChange={() => toggleCategory(category.id)} className="size-4 shrink-0 accent-teal-700"/>
              <span>{index + 1}. {category.title}</span>
            </label>)}</div>
        </fieldset>
        {selectionError ? <p role="alert" className="mt-2 text-sm font-semibold text-red-700">{selectionError}</p> : null}
        <button type="submit" className={`${primaryButton} mt-3 w-full`}><PrinterIcon/>Print / Save as PDF</button>
      </form>
      <div className="mt-4 border-t border-slate-200 pt-4">
        <p className="text-xs font-bold uppercase tracking-wide text-slate-500">CSV Export</p>
        <form action="/super-admin/reports/export" className="mt-2 grid min-w-0 gap-2 sm:grid-cols-[minmax(10rem,1fr)_auto] sm:items-end"><input type="hidden" name="from" value={period.startDate}/><input type="hidden" name="to" value={period.endDate}/>{scopeQuery ? <input type="hidden" name="branch" value={scopeQuery}/> : null}<label htmlFor="report-dataset" className="min-w-0 text-sm font-semibold text-slate-700">Dataset<span className="relative mt-1 block"><select id="report-dataset" name="dataset" className={`${control} appearance-none pr-10`}>{datasets.map(([value, label]) => <option key={value} value={value}>{label}</option>)}</select><Chevron /></span></label><button type="submit" className={secondaryButton}><DownloadIcon/>Download CSV</button></form>
      </div>
    </section> : null}
  </div>
}
