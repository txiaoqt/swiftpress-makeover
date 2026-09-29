import { ReportingAndExport } from '../../../../components/super-admin/reporting-and-export'
import { ReportPrintControl } from '../../../../components/super-admin/report-print-control'
import { requireSuperAdmin } from '../../../../lib/auth/super-admin'
import { getSuperAdminReport, normalizeBranch, normalizeReportPeriod } from '../../../../lib/super-admin/reporting-and-export'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

export default async function SuperAdminReportPrintPage({ searchParams }: { searchParams: SearchParams }) {
  await requireSuperAdmin()
  const query = await searchParams
  const branch = normalizeBranch(query.branch)
  const period = normalizeReportPeriod(query)
  const report = await getSuperAdminReport(branch, period)
  const back = new URLSearchParams({ period: period.mode })
  if (branch) back.set('branch', branch)
  if (period.mode === 'custom') { back.set('from', period.startDate); back.set('to', period.endDate) }
  return <main className="staff-report-print bg-white text-slate-900">
    <ReportPrintControl backHref={`/super-admin/reports?${back}`} title={`SwiftPress Management Report - ${report.report.selected_branch_name ?? 'All branches'}`}/>
    <article className="staff-formal-report mx-auto max-w-5xl p-6">
      <header className="staff-formal-cover border-b border-slate-300 pb-5"><p className="text-sm font-bold uppercase tracking-wide text-[#17365d]">SwiftPress</p>
        <h1 className="mt-2 text-3xl font-bold">Super Admin Reporting &amp; Export</h1>
        <p className="mt-3">{report.report.selected_branch_name ?? 'All branches'} · {period.startDate} to {period.endDate}</p>
        <p className="text-sm">Generated {new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' }).format(new Date(report.report.generated_at))} · Prepared by Super Admin</p>
      </header>
      <div className="staff-formal-summary mt-6"><ReportingAndExport report={report} period={period} printMode/></div>
      <aside className="staff-formal-notes mt-8 border-t border-slate-300 pt-4 text-xs text-slate-600"><h2 className="font-bold">Report notes</h2>
        <p>Current snapshots reflect state at report generation. Revenue uses successful payment date; business dates use Asia/Manila. Walk-In visits are not unique physical persons. Material utilization comes from recorded inventory transactions and configuration, not printer sensors. Tarpaulin production is separate from Standard queue performance. This internal management report is not an accounting financial statement.</p>
      </aside>
    </article>
  </main>
}
