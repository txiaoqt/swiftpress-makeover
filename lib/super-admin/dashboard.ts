import 'server-only'
import { getPublicShopBranding } from '../public/shop-branding'
import { getBranchManagementForRender } from './branch-management'
import { getSuperAdminReport, normalizeBranch, normalizeReportPeriod } from './reporting-and-export'

export function dashboardFilters(query: Record<string, string | string[] | undefined>) {
  if (Object.keys(query).some((key) => key !== 'branch' && key !== 'period')) throw new Error('Only branch and period filters are supported on the dashboard.')
  if (query.period === 'custom') throw new Error('Custom date ranges are available under Detailed Reporting.')
  const branch = normalizeBranch(query.branch)
  const period = normalizeReportPeriod(query)
  if (period.mode === 'custom') throw new Error('Custom date ranges are available under Detailed Reporting.')
  return { branch, period }
}

export async function getDashboard({ branch, period }: ReturnType<typeof dashboardFilters>) {
  const [report, branchManagement, { shop_name: shopName }] = await Promise.all([
    getSuperAdminReport(branch, period), getBranchManagementForRender(), getPublicShopBranding(),
  ])
  const selectedBranch = report.report.selected_branch_id
  const scopedManagedBranches = selectedBranch ? branchManagement.branches.filter((item) => item.id === selectedBranch) : branchManagement.branches
  const branchAdminCount = scopedManagedBranches.filter((item) => item.branch_admin !== null).length
  // Exclude customer histories, cancellation data and payment reconciliation.
  const { report: scope, branches, kpis, order_operations, revenue_payments,
    branch_performance, service_performance, inventory_status } = report
  return {
    period, branchAdminCount, shopName,
    report: { report: scope, branches, kpis, order_operations, revenue_payments,
      branch_performance, service_performance, inventory_status },
  }
}

export type DashboardData = Awaited<ReturnType<typeof getDashboard>>
