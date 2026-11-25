import { CancelledOrders } from '../../components/order/cancelled-orders'
import type { ReactNode } from 'react'
import { collectionLabel, reportFinancialValue } from '../../lib/payments/reporting-classification'

import type { ReportPeriod, SuperAdminReport } from '../../lib/super-admin/reporting-and-export'
import { ReportControls } from './report-controls'
import { DailySalesTable, InventoryStatusTable } from './reporting-data-tables'
import { ReportSectionNavigation } from './report-section-navigation'
import { SUPER_ADMIN_STAT_CARD_SURFACE, SUPER_ADMIN_STAT_ICON } from './stat-card-styles'
import { StatusBadge } from './status-badge'

const money = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
const financial = (report: SuperAdminReport, amount: number) => reportFinancialValue(report.financialReconciliation, amount, money)
const financialCount = (report: SuperAdminReport, count: number) => reportFinancialValue(report.financialReconciliation, count)
const quantity = new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 })
const dateTime = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' })
const calendarDate = new Intl.DateTimeFormat('en-PH', { timeZone: 'UTC', dateStyle: 'medium' })
const calendarDateWithoutYear = new Intl.DateTimeFormat('en-PH', { timeZone: 'UTC', month: 'short', day: 'numeric' })

type ReportIconName = 'scope' | 'calendar' | 'clock' | 'orders' | 'completed' | 'revenue' | 'customers' | 'queue' | 'warning'

function ReportIcon({ name, className = 'size-5' }: { name: ReportIconName; className?: string }) {
  const paths: Record<ReportIconName, ReactNode> = {
    scope: <><circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/></>,
    calendar: <><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 10h18M8 14h.01M12 14h.01M16 14h.01M8 18h.01M12 18h.01"/></>,
    clock: <><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></>,
    orders: <><path d="M8 3h8l3 3v15H5V3h3Z"/><path d="M9 3v4h6V3M9 12h6M9 16h6"/></>,
    completed: <><circle cx="12" cy="12" r="9"/><path d="m8 12 2.5 2.5L16 9"/></>,
    revenue: <><rect x="3" y="6" width="18" height="12" rx="2"/><circle cx="12" cy="12" r="3"/><path d="M6 9v6M18 9v6"/></>,
    customers: <><circle cx="9" cy="9" r="3"/><circle cx="17" cy="10" r="2"/><path d="M3 20c0-4 2-6 6-6s6 2 6 6M15 15c3 0 5 1.5 5 4"/></>,
    queue: <><path d="m12 3 8 4-8 4-8-4 8-4Z"/><path d="m4 12 8 4 8-4M4 17l8 4 8-4"/></>,
    warning: <><path d="M10.3 3.8 2.7 18a2 2 0 0 0 1.8 3h15a2 2 0 0 0 1.8-3L13.7 3.8a2 2 0 0 0-3.4 0Z"/><path d="M12 9v4M12 17h.01"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className={`${className} fill-none stroke-current stroke-[1.8]`} strokeLinecap="round" strokeLinejoin="round">{paths[name]}</svg>
}

function InfoNote({ children }: { children: ReactNode }) {
  return <div className="flex items-start gap-2 text-sm text-slate-600"><span aria-hidden="true" className="mt-0.5 flex size-5 shrink-0 items-center justify-center rounded-full bg-sky-100 text-xs font-bold text-sky-800">i</span><p className="leading-5">{children}</p></div>
}

function Section({ title, note, children, compact = false }: { title: string; note?: ReactNode; children: ReactNode; compact?: boolean }) {
  return <section className={`rounded-xl border border-slate-200 bg-white shadow-sm ${compact ? 'p-4 sm:p-5' : 'p-5 sm:p-6'}`}><div className="mb-4"><h2 className="text-lg font-bold text-[#17365d]">{title}</h2>{note ? <div className="mt-1 text-sm text-slate-600">{note}</div> : null}</div>{children}</section>
}

function Empty({ children }: { children: ReactNode }) {
  return <p className="rounded-lg bg-slate-50 px-4 py-3 text-sm text-slate-600">{children}</p>
}

function Table<T>({ rows, columns, empty }: { rows: T[]; columns: Array<{ label: string; align?: 'left' | 'right'; render: (row: T) => ReactNode }>; empty: string }) {
  if (!rows.length) return <Empty>{empty}</Empty>
  return <div className="overflow-x-auto rounded-lg border border-slate-200"><table className="min-w-full divide-y divide-slate-200 text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500"><tr>{columns.map(column => <th key={column.label} scope="col" className={`whitespace-nowrap px-4 py-3 font-semibold ${column.align === 'right' ? 'text-right' : ''}`}>{column.label}</th>)}</tr></thead><tbody className="divide-y divide-slate-100">{rows.map((row, index) => <tr key={index} className="align-middle">{columns.map(column => <td key={column.label} className={`whitespace-nowrap px-4 py-3 text-slate-700 ${column.align === 'right' ? 'text-right tabular-nums' : ''}`}>{column.render(row)}</td>)}</tr>)}</tbody></table></div>
}

function Metric({ label, value, icon, context, tone = 'normal' }: { label: string; value: ReactNode; icon: ReportIconName; context: string; tone?: 'normal' | 'revenue' | 'warning' | 'queue' }) {
  const railAppearance = tone === 'warning' ? 'bg-amber-500' : tone === 'revenue' ? 'bg-emerald-600' : tone === 'queue' ? 'bg-sky-600' : 'bg-blue-600'
  const iconAppearance = tone === 'warning' ? 'bg-amber-50 text-amber-700 ring-amber-200 group-hover:bg-amber-100 group-hover:ring-amber-300' : tone === 'revenue' ? 'bg-emerald-50 text-emerald-700 ring-emerald-100 group-hover:bg-emerald-100 group-hover:ring-emerald-200' : tone === 'queue' ? 'bg-sky-50 text-sky-700 ring-sky-100 group-hover:bg-sky-100 group-hover:ring-sky-200' : 'bg-blue-50 text-blue-700 ring-blue-100 group-hover:bg-blue-100 group-hover:ring-blue-200'
  return <div className={`${SUPER_ADMIN_STAT_CARD_SURFACE} p-4`}><div className="flex items-start justify-between gap-3"><div className="flex min-w-0 items-center gap-2.5"><span aria-hidden="true" className={`h-6 w-1 shrink-0 rounded-full ${railAppearance}`}/><p className="min-w-0 text-xs font-medium leading-5 text-slate-600">{label}</p></div><span className={`grid size-10 place-items-center rounded-full ${SUPER_ADMIN_STAT_ICON} ${iconAppearance}`}><ReportIcon name={icon}/></span></div><p className="mt-3 min-w-0 text-2xl font-extrabold tabular-nums text-[#0f2856] [overflow-wrap:anywhere]">{value}</p><p className="mt-auto pt-3 text-xs leading-5 text-slate-500">{context}</p></div>
}

function MiniStat({ label, value }: { label: string; value: ReactNode }) {
  return <div><dt className="text-xs font-medium text-slate-500">{label}</dt><dd className="mt-1 font-bold tabular-nums text-[#17365d]">{value}</dd></div>
}

function Badge({ children, tone }: { children: ReactNode; tone: 'green' | 'amber' | 'red' | 'gray' | 'blue' }) {
  return <StatusBadge tone={tone === 'green' ? 'emerald' : tone === 'gray' ? 'slate' : tone}>{children}</StatusBadge>
}

function unit(value: string): string { return value.replaceAll('_', ' ') }
function dateLabel(value: string): string { return calendarDate.format(new Date(`${value}T00:00:00Z`)) }
function periodLabel(startDate: string, endDate: string): string {
  if (startDate === endDate) return dateLabel(startDate)
  const start = new Date(`${startDate}T00:00:00Z`)
  const end = new Date(`${endDate}T00:00:00Z`)
  if (start.getUTCFullYear() === end.getUTCFullYear()) return `${calendarDateWithoutYear.format(start)} – ${calendarDate.format(end)}`
  return `${calendarDate.format(start)} – ${calendarDate.format(end)}`
}
function duration(value: number | null): string {
  if (value === null) return 'Not available'
  const seconds = Math.round(value)
  const hours = Math.floor(seconds / 3600)
  const minutes = Math.floor((seconds % 3600) / 60)
  const remainder = seconds % 60
  return [hours ? `${hours} hr` : '', minutes ? `${minutes} min` : '', remainder || (!hours && !minutes) ? `${remainder} sec` : ''].filter(Boolean).join(' ')
}

export function ReportingAndExport({ shopName, report, period, printMode = false }: { shopName: string; report: SuperAdminReport; period: ReportPeriod; printMode?: boolean }) {
  const scope = report.report.selected_branch_name ?? 'All branches'
  const k = report.kpis
  const statusCounts = report.order_operations.current_status_counts
  const queueHasActivity = report.queue_performance.queue_entries > 0
  const tarpaulinHasActivity = report.tarpaulin_production.orders_received > 0 || report.tarpaulin_production.completed_orders > 0 || report.tarpaulin_production.pieces_received > 0 || report.tarpaulin_production.square_feet_received > 0

  return <div className={printMode ? 'space-y-5' : 'mx-auto max-w-7xl space-y-5 px-4 py-7 sm:px-8'}>
    {!printMode ? <header className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between"><div className="min-w-0"><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Reporting &amp; Export</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600 sm:text-base">Monitor sales, operations, inventory, and customer activity across {shopName}.</p></div><ReportControls key={`${period.mode}:${period.startDate}:${period.endDate}`} report={report} period={period}/></header> : null}

    <section aria-label="Report context" className="rounded-xl border border-slate-200 bg-white px-4 py-3 shadow-sm"><dl className="grid gap-4 sm:grid-cols-3 sm:divide-x sm:divide-slate-200"><div className="flex items-center gap-3 sm:px-4 sm:first:pl-0"><span className="grid size-10 shrink-0 place-items-center rounded-full bg-slate-50 text-[#17365d]"><ReportIcon name="scope"/></span><MiniStat label="Scope" value={scope}/></div><div className="flex items-center gap-3 sm:px-4"><span className="grid size-10 shrink-0 place-items-center rounded-full bg-slate-50 text-[#17365d]"><ReportIcon name="calendar"/></span><MiniStat label="Reporting Period" value={periodLabel(period.startDate, period.endDate)}/></div><div className="flex items-center gap-3 sm:px-4"><span className="grid size-10 shrink-0 place-items-center rounded-full bg-slate-50 text-[#17365d]"><ReportIcon name="clock"/></span><MiniStat label="Generated" value={dateTime.format(new Date(report.report.generated_at))}/></div></dl></section>

    <ReportSectionNavigation printMode={printMode} overview={<><section className="@container" aria-labelledby="overview-heading"><h2 id="overview-heading" className="text-2xl font-extrabold text-[#0f2856]">Overview</h2><p className="mt-1 text-sm text-slate-600">Key metrics and activity summary for the selected period.</p><div className="mt-4 grid min-w-0 gap-4 @min-[72rem]:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]"><div className="@container min-w-0 rounded-xl border border-slate-200 bg-white p-4 shadow-sm"><div className="mb-3 flex items-center justify-between gap-3"><h3 className="font-bold text-[#0f2856]">Business Performance</h3><span className="rounded-full bg-slate-100 px-3 py-1 text-xs text-slate-600">Selected period</span></div><div className="grid min-w-0 gap-3 @min-[29rem]:grid-cols-2 @min-[59rem]:grid-cols-4"><Metric label="Orders Received" value={quantity.format(k.orders_received)} icon="orders" context="Total orders in selected period"/><Metric label="Completed Orders" value={quantity.format(k.completed_orders)} icon="completed" context="Orders completed and released"/><Metric label={collectionLabel(report.financialReconciliation)} value={financial(report, k.collected_revenue)} icon="revenue" context="Successful payments" tone="revenue"/><Metric label="Customers Served" value={quantity.format(k.total_customers_served)} icon="customers" context="Registered customers and Walk-Ins"/></div></div><div className="@container min-w-0 rounded-xl border border-slate-200 bg-white p-4 shadow-sm"><div className="mb-3 flex items-center justify-between gap-3"><h3 className="font-bold text-[#0f2856]">Current Status</h3><span className="rounded-full bg-slate-100 px-3 py-1 text-xs text-slate-600">Live snapshot</span></div><div className="grid min-w-0 gap-3 @min-[29rem]:grid-cols-2"><Metric label="Standard Queue" value={quantity.format(k.current_standard_queue_count)} icon="queue" context="Orders in queue" tone="queue"/><Metric label="Low Stock" value={quantity.format(k.low_stock_items)} icon="warning" context="Items below minimum stock" tone="warning"/></div></div></div></section>

    <div className="grid gap-5 lg:grid-cols-2"><Section title="Order & Customer Activity" compact><div><h3 className="text-xs font-bold uppercase tracking-wide text-slate-500">Period Activity</h3><dl className="mt-3 grid grid-cols-2 gap-x-4 gap-y-3 text-sm sm:grid-cols-3"><MiniStat label="Confirmed" value={k.confirmed_orders}/><MiniStat label="Released" value={k.released_orders}/><MiniStat label="Registered Orders" value={k.registered_orders}/><MiniStat label="Walk-In Visits / Orders" value={k.walk_in_customer_visits}/><MiniStat label="Unique Registered Customers" value={k.unique_registered_customers}/><MiniStat label="Peak Order Hour" value={report.order_operations.peak_ordering_hour === null ? 'Not available' : `${report.order_operations.peak_ordering_hour}:00`}/></dl><div className="mt-3"><InfoNote>Walk-In visits represent Walk-In orders, not unique customers.</InfoNote></div></div><div className="mt-5 border-t border-slate-200 pt-4"><h3 className="text-xs font-bold uppercase tracking-wide text-slate-500">Current Order Status</h3><div className="mt-3 flex flex-wrap gap-2"><Badge tone="gray">Pending {statusCounts.pending}</Badge><Badge tone="blue">Confirmed {statusCounts.confirmed}</Badge><Badge tone="blue">Processing {statusCounts.processing}</Badge><Badge tone="amber">Ready for Claiming {statusCounts.ready_for_claiming}</Badge><Badge tone="green">Completed {statusCounts.completed}</Badge></div></div></Section>
      <Section title="Revenue & Payments" note={report.financialReconciliation ? "Successful payments on noncancelled orders. Average Order Value uses noncancelled quotations." : "Financial metrics are temporarily unavailable."} compact><div className="grid grid-cols-2 gap-3"><Metric label="Successful Payments" value={financialCount(report, k.successful_payment_count)} icon="revenue" context="Total successful payments" tone="revenue"/><Metric label="Average Order Value" value={financial(report, k.average_order_value)} icon="orders" context="Average quotation per order created in the selected period" tone="queue"/></div><div className="mt-5 grid gap-5 border-t border-slate-200 pt-4 sm:grid-cols-2"><div><h3 className="text-xs font-bold uppercase tracking-wide text-slate-500">Payment Method</h3><dl className="mt-3 space-y-3 text-sm"><MiniStat label="Cash" value={financial(report, report.revenue_payments.by_payment_method.cash)}/><MiniStat label="GCash Counter" value={financial(report, report.revenue_payments.by_payment_method.gcash_counter)}/><MiniStat label="GCash Online" value={financial(report, report.revenue_payments.by_payment_method.gcash_online)}/></dl></div><div><h3 className="text-xs font-bold uppercase tracking-wide text-slate-500">Customer Type</h3><dl className="mt-3 space-y-3 text-sm"><MiniStat label="Registered" value={financial(report, report.revenue_payments.by_order_type.registered)}/><MiniStat label="Walk-In" value={financial(report, report.revenue_payments.by_order_type.walk_in)}/></dl></div></div></Section></div></>} sales={<>

    <Section title="Daily Sales">{report.financialReconciliation
      ? <DailySalesTable collectionTitle={collectionLabel(report.financialReconciliation)} paymentTitle="Successful Payments" financialAvailable={true} rows={report.daily_sales}/>
      : <><p role="status">Financial breakdown is temporarily unavailable.</p>
        <Table rows={report.daily_sales} empty="No daily activity was recorded for this period." columns={[
          { label: 'Date', render: row => row.date },
          { label: 'Orders Received', align: 'right', render: row => row.orders_received },
          { label: 'Successful Payments', align: 'right', render: row => financialCount(report, row.successful_payments) },
          { label: collectionLabel(report.financialReconciliation), align: 'right', render: row => financial(report, row.collected_revenue) },
        ]}/></>}</Section></>} performance={<>
    <Section title="Service Performance"><Table rows={report.service_performance} empty="No service activity was recorded for this period." columns={[{ label: 'Service', render: row => row.service_display_name },{ label: 'Orders', align: 'right', render: row => row.orders_received },{ label: 'Share', align: 'right', render: row => `${row.percentage_of_orders}%` },{ label: 'Completed', align: 'right', render: row => row.completed_orders },{ label: 'Successful Payments', align: 'right', render: row => financialCount(report, row.successful_payments) },{ label: collectionLabel(report.financialReconciliation), align: 'right', render: row => financial(report, row.collected_revenue) },{ label: 'Average Order Value', align: 'right', render: row => financial(report, row.average_order_value) },{ label: 'Output', align: 'right', render: row => row.output_quantity === null ? 'Not available' : `${quantity.format(row.output_quantity)} ${unit(row.output_unit)}` }]}/></Section>
    <Section title="Branch Performance" note="Selected-period performance with current operational status."><Table rows={report.branch_performance} empty="No branches are available for this scope." columns={[{ label: 'Branch', render: row => row.branch_name },{ label: 'Status', render: row => <Badge tone={row.branch_is_active ? 'green' : 'gray'}>{row.branch_is_active ? 'Active' : 'Inactive'}</Badge> },{ label: 'Orders', align: 'right', render: row => row.orders_received },{ label: 'Confirmed', align: 'right', render: row => row.confirmed_orders },{ label: 'Completed', align: 'right', render: row => row.completed_orders },{ label: collectionLabel(report.financialReconciliation), align: 'right', render: row => financial(report, row.collected_revenue) },{ label: 'Released', align: 'right', render: row => row.released_orders },{ label: 'Inventory Movements', align: 'right', render: row => row.inventory_transaction_count },{ label: 'Current Queue', align: 'right', render: row => row.current_standard_queue_count }]}/></Section></>} inventory={<>
    <Section title="Inventory Status" note="Current stock levels across the selected scope."><InventoryStatusTable rows={report.inventory_status}/></Section>
    <Section title="Inventory Movement" note={<InfoNote>Based on recorded inventory transactions.</InfoNote>}><Table rows={report.resource_utilization} empty="No inventory movements were recorded for this period." columns={[{ label: 'Branch', render: row => row.branch_name },{ label: 'Item', render: row => row.item_display_name },{ label: 'Restock', align: 'right', render: row => `${quantity.format(row.manual_restock)} ${unit(row.base_unit)}` },{ label: 'Adjustment', align: 'right', render: row => `${quantity.format(row.manual_adjustment)} ${unit(row.base_unit)}` },{ label: 'System Adjustment', align: 'right', render: row => `${quantity.format(row.system_adjustment)} ${unit(row.base_unit)}` },{ label: 'Transfer Dispatch', align: 'right', render: row => `${quantity.format(row.transfer_dispatch)} ${unit(row.base_unit)}` },{ label: 'Transfer Receipt', align: 'right', render: row => `${quantity.format(row.transfer_receipt)} ${unit(row.base_unit)}` },{ label: 'Transfer Return', align: 'right', render: row => `${quantity.format(row.transfer_return)} ${unit(row.base_unit)}` },{ label: 'Automatic Consumption', align: 'right', render: row => `${quantity.format(row.automatic_consumption)} ${unit(row.base_unit)}` },{ label: 'Reporting Unit', align: 'right', render: row => row.consumption_in_reporting_unit === null ? 'Not available' : `${quantity.format(row.consumption_in_reporting_unit)} ${unit(row.reporting_unit ?? '')}` },{ label: 'Net Movement', align: 'right', render: row => `${quantity.format(row.net_movement)} ${unit(row.base_unit)}` },{ label: 'Transactions', align: 'right', render: row => row.transaction_count }]}/></Section></>} operations={<>

    <div className="grid gap-5 lg:grid-cols-2"><Section title="Standard Queue Performance" note="Standard production queue." compact><div><h3 className="text-xs font-bold uppercase tracking-wide text-slate-500">Current Status</h3><dl className="mt-2"><MiniStat label="Current Queue" value={report.queue_performance.current_standard_queue_count}/></dl></div>{queueHasActivity ? <><div className="mt-5 border-t border-slate-200 pt-4"><h3 className="text-xs font-bold uppercase tracking-wide text-slate-500">Selected Period</h3><dl className="mt-3 grid grid-cols-2 gap-3 text-sm sm:grid-cols-3"><MiniStat label="Entries" value={report.queue_performance.queue_entries}/><MiniStat label="Average Wait" value={duration(report.queue_performance.average_queue_wait_seconds)}/><MiniStat label="Longest Wait" value={duration(report.queue_performance.longest_queue_wait_seconds)}/><MiniStat label="Average Job Time" value={duration(report.queue_performance.average_job_duration_seconds)}/><MiniStat label="Confirmation to Ready" value={duration(report.queue_performance.average_confirmation_to_ready_seconds)}/></dl></div><div className="mt-4"><Table rows={report.queue_performance.branches} empty="No branch queue activity was recorded for this period." columns={[{ label: 'Branch', render: row => row.branch_name },{ label: 'Entries', align: 'right', render: row => row.queue_entries },{ label: 'Average Wait', align: 'right', render: row => duration(row.average_queue_wait_seconds) }]}/></div></> : <div className="mt-4"><Empty>No Standard queue activity was recorded for this period.</Empty></div>}</Section>
      <Section title="Tarpaulin Production" note="Production activity for the selected period." compact>{tarpaulinHasActivity ? <><dl className="grid grid-cols-2 gap-3 text-sm sm:grid-cols-4"><MiniStat label="Orders" value={report.tarpaulin_production.orders_received}/><MiniStat label="Completed" value={report.tarpaulin_production.completed_orders}/><MiniStat label="Pieces" value={report.tarpaulin_production.pieces_received}/><MiniStat label="Area" value={`${quantity.format(report.tarpaulin_production.square_feet_received)} sq ft`}/></dl><div className="mt-4"><Table rows={report.tarpaulin_production.branches} empty="No branch production activity was recorded for this period." columns={[{ label: 'Branch', render: row => row.branch_name },{ label: 'Orders', align: 'right', render: row => row.orders_received },{ label: 'Pieces', align: 'right', render: row => row.pieces_received },{ label: 'Area (sq ft)', align: 'right', render: row => quantity.format(row.square_feet_received) }]}/></div></> : <Empty>No Tarpaulin production was recorded for this period.</Empty>}</Section></div></>} customers={<>

    <Section title="Registered Customer Activity"><Table rows={report.customer_activity.registered_customers} empty="No registered customer activity was recorded for this period." columns={[{ label: 'Customer', render: row => row.customer_display_name },{ label: 'Branch', render: row => row.branch_name },{ label: 'Orders', align: 'right', render: row => row.orders_received },{ label: 'Successful Payments', align: 'right', render: row => financialCount(report, row.successful_payments) },{ label: collectionLabel(report.financialReconciliation), align: 'right', render: row => financial(report, row.collected_revenue) },{ label: 'Last Activity', render: row => dateTime.format(new Date(row.last_activity_at)) }]}/></Section></>} />
  <CancelledOrders history={report.cancelledOrders ?? null} showBranch={report.report.scope === 'all_branches'} printMode={printMode}/></div>
}
