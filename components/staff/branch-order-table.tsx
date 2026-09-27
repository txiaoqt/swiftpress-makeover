import { formatMoney, formatStaffDate, humanize, type BranchOrderSummary } from '../../lib/staff/branch-admin-workspace'
import { ClickableOrderRow } from './clickable-order-row'

export function StatusBadge({ status }: { status: string }) {
  const color = status === 'pending' ? 'bg-amber-50 text-amber-800 ring-amber-200' : status === 'confirmed' ? 'bg-blue-50 text-blue-800 ring-blue-200' : status === 'processing' ? 'bg-violet-50 text-violet-800 ring-violet-200' : status === 'ready_for_claiming' ? 'bg-teal-50 text-teal-800 ring-teal-200' : 'bg-emerald-50 text-emerald-800 ring-emerald-200'
  return <span className={`inline-flex rounded-full px-2.5 py-1 text-xs font-bold ring-1 ring-inset ${color}`}>{humanize(status)}</span>
}

export function TypeBadge({ type }: { type: 'registered' | 'walk_in' }) {
  return <span className={`inline-flex rounded-full px-2.5 py-1 text-xs font-semibold ${type === 'registered' ? 'bg-indigo-50 text-indigo-700' : 'bg-teal-50 text-teal-700'}`}>{type === 'registered' ? 'Registered' : 'Walk-in'}</span>
}

export function BranchOrderTable({ orders, emptyMessage, emptyDescription = 'Try another status or filter.' }: { orders: BranchOrderSummary[]; emptyMessage: string; emptyDescription?: string }) {
  if (!orders.length) return <div className="rounded-xl border border-dashed border-slate-300 bg-white px-5 py-12 text-center"><p className="font-semibold text-slate-700">{emptyMessage}</p><p className="mt-1 text-sm text-slate-500">{emptyDescription}</p></div>
  return <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white"><table className="w-full min-w-[1040px] text-left text-sm"><thead className="border-b border-slate-200 bg-slate-50 text-xs uppercase tracking-wide text-slate-600"><tr><th className="px-4 py-3">Order Reference</th><th className="px-4 py-3">Customer</th><th className="px-4 py-3">Type</th><th className="px-4 py-3">Service</th><th className="px-4 py-3">Queue / Lane</th><th className="px-4 py-3">Total</th><th className="px-4 py-3">Submitted</th><th className="px-4 py-3">Status</th></tr></thead><tbody className="divide-y divide-slate-200">{orders.map((order) => <ClickableOrderRow key={order.id} href={`/staff/orders/${order.id}`} accessibleLabel={`Open order ${order.orderReference}`}><td className="px-4 py-3.5 font-bold text-[#19285f]">{order.orderReference}</td><td className="px-4 py-3.5"><span className="block max-w-44 truncate" title={order.customerDisplayName}>{order.customerDisplayName}</span></td><td className="px-4 py-3.5"><TypeBadge type={order.orderType} /></td><td className="px-4 py-3.5">{order.serviceDisplayName}</td><td className="whitespace-nowrap px-4 py-3.5 font-semibold text-slate-700">{order.queueLane ? `${order.queueLane === 'standard' ? 'Standard' : 'Tarpaulin'}${order.queuePosition === null ? '' : ` #${order.queuePosition}`}` : '—'}</td><td className="px-4 py-3.5 font-semibold">{formatMoney(order.totalAmount)}</td><td className="whitespace-nowrap px-4 py-3.5 text-xs text-slate-600">{formatStaffDate(order.createdAt)}</td><td className="px-4 py-3.5"><StatusBadge status={order.status} /></td></ClickableOrderRow>)}</tbody></table></div>
}
