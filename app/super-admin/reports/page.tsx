import { ProtectedScreen } from '@/components/layout/protected-screen'
import { RememberSummary } from '@/components/layout/screen-preview'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import Link from '@/web/link'

import { ReportingAndExport } from '../../../components/super-admin/reporting-and-export'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { getSuperAdminReport, normalizeBranch, normalizeReportPeriod } from '../../../lib/super-admin/reporting-and-export'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

export default function SuperAdminReportsPage({ searchParams }: { searchParams: SearchParams }) {
  return (
    <ProtectedScreen role="super_admin" title="Reporting & Export" filters={searchParams}>
      <Content searchParams={searchParams} />
    </ProtectedScreen>
  )
}

async function Content({ searchParams }: { searchParams: SearchParams }) {
  const [, query] = await Promise.all([requireSuperAdmin(), searchParams])
  let branch: string | null
  let period: ReturnType<typeof normalizeReportPeriod>
  try {
    branch = normalizeBranch(query.branch)
    period = normalizeReportPeriod(query)
  } catch (error) {
    return <main className="mx-auto max-w-3xl px-4 py-8 sm:px-8"><h1 className="text-2xl font-bold text-[#17365d]">Reporting &amp; Export</h1>
      <p role="alert" className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-red-800">{error instanceof Error ? error.message : 'Invalid report parameters.'}</p>
      <Link href="/super-admin/reports" className="mt-4 inline-flex min-h-11 items-center rounded-lg bg-[#17365d] px-4 text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Return to reports</Link></main>
  }
  const [report, { shop_name: shopName }] = await Promise.all([
    getSuperAdminReport(branch, period), getPublicShopBranding(),
  ])
  return <main>
    <RememberSummary facts={{ 'Active orders': report.kpis.active_orders, 'Completed orders': report.kpis.completed_orders, 'Low stock': report.kpis.low_stock_items }} />
    <ReportingAndExport shopName={shopName} report={report} period={period}/></main>
}
