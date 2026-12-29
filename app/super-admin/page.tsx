import { ProtectedScreen } from '@/components/layout/protected-screen'
import { RememberSummary } from '@/components/layout/screen-preview'
import Link from '@/web/link'
import { DashboardView } from '@/components/super-admin/dashboard-view'
import { dashboardFilters, getDashboard } from '@/lib/super-admin/dashboard'

type SearchParams = Promise<Record<string, string | string[] | undefined>>
export default function SuperAdminPage({ searchParams }: { searchParams: SearchParams }) {
  return (
    <ProtectedScreen role="super_admin" title="Dashboard" filters={searchParams}>
      <Content searchParams={searchParams} />
    </ProtectedScreen>
  )
}

async function Content({ searchParams }: { searchParams: SearchParams }) {
  const query = await searchParams
  let filters
  try {
    filters = dashboardFilters(query)
  } catch (error) {
    return <main className="mx-auto max-w-3xl px-4 py-8 sm:px-8"><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Dashboard</h1><p role="alert" className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-red-800">{error instanceof Error ? error.message : 'Invalid dashboard filters.'}</p><Link href="/super-admin" className="mt-4 inline-flex min-h-11 items-center rounded-lg bg-[#17365d] px-4 text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Return to dashboard</Link></main>
  }

  const data = await getDashboard(filters)
  const { report } = data
  return <>
    <RememberSummary facts={{ 'Active orders': report.kpis.active_orders, 'Completed orders': report.kpis.completed_orders, 'Low stock': report.kpis.low_stock_items }} />
    <DashboardView {...data} />
  </>
}
