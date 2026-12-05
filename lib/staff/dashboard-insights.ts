import 'server-only'
import { requireBranchAdmin } from '../auth/branch-admin'
import { getBranchAdminReport, type ReportPeriod } from './branch-admin-reports'

type Counts = { pending: number; confirmed: number; processing: number; readyForClaiming: number; completed: number }
export type DashboardInsights = {
  dailySales: Array<{ date: string; ordersReceived: number }>
  statusCounts: Counts
  inventoryCounts: { total: number; inStock: number; lowStock: number; outOfStock: number }
}

export async function getDashboardInsights(period: ReportPeriod): Promise<DashboardInsights> {
  const { supabase, branchId } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_admin_dashboard_insights', { p_start_date: period.startDate, p_end_date: period.endDate })
  if (error?.code === 'PGRST202' || error?.code === '42883') {
    const report = await getBranchAdminReport(period)
    return { dailySales: report.dailySales, statusCounts: report.orderOperations.currentStatusCounts,
      inventoryCounts: { total: report.inventoryStatus.length, inStock: report.inventoryStatus.filter(x => x.stockStatus === 'in_stock').length,
        lowStock: report.inventoryStatus.filter(x => x.stockStatus === 'low_stock').length, outOfStock: report.inventoryStatus.filter(x => x.stockStatus === 'out_of_stock').length } }
  }
  const record = (x: unknown): x is Record<string, unknown> => !!x && typeof x === 'object' && !Array.isArray(x)
  const count = (x: unknown): x is number => typeof x === 'number' && Number.isSafeInteger(x) && x >= 0
  const keys = (x: Record<string, unknown>, names: string[]) => Object.keys(x).length === names.length && names.every(n => n in x)
  if (error || !record(data) || !keys(data, ['branch_id','start_date','end_date','daily_orders','status_counts','inventory_counts']) || data.branch_id !== branchId || data.start_date !== period.startDate || data.end_date !== period.endDate ||
      !record(data.status_counts) || !keys(data.status_counts, ['pending','confirmed','processing','ready_for_claiming','completed']) || !Object.values(data.status_counts).every(count) ||
      !record(data.inventory_counts) || !keys(data.inventory_counts, ['total','in_stock','low_stock','out_of_stock']) || !Object.values(data.inventory_counts).every(count) || !Array.isArray(data.daily_orders)) throw new Error('Dashboard overview could not be verified.')
  const days = Math.round((Date.parse(period.endDate) - Date.parse(period.startDate)) / 86400000) + 1
  const dailySales = data.daily_orders.map((row: unknown, i: number) => {
    const expected = new Date(Date.parse(period.startDate) + i * 86400000).toISOString().slice(0,10)
    if (!record(row) || !keys(row, ['date','orders_received']) || row.date !== expected || !count(row.orders_received)) throw new Error('Invalid dashboard daily orders.')
    return { date: row.date as string, ordersReceived: row.orders_received }
  })
  const s = data.status_counts, v = data.inventory_counts
  if (dailySales.length !== days || (v.in_stock as number) + (v.low_stock as number) + (v.out_of_stock as number) !== v.total) throw new Error('Invalid dashboard overview totals.')
  return { dailySales, statusCounts: { pending: s.pending as number, confirmed: s.confirmed as number, processing: s.processing as number, readyForClaiming: s.ready_for_claiming as number, completed: s.completed as number },
    inventoryCounts: { total: v.total as number, inStock: v.in_stock as number, lowStock: v.low_stock as number, outOfStock: v.out_of_stock as number } }
}
