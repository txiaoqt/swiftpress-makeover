import type { CancelledOrdersReport } from '../../lib/reporting/cancelled-orders'

const dateTime = new Intl.DateTimeFormat('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' })

export function CancelledOrders({ history, showBranch = false, printMode = false }: {
  history: CancelledOrdersReport | null; showBranch?: boolean; printMode?: boolean
}) {
  if (!history || history.total_count === 0) return null
  return <section aria-label="Cancelled Orders" className={printMode ? 'staff-formal-section' : 'mt-5 rounded-xl border border-slate-200 bg-white p-5 shadow-sm'}>
    <h2 className="text-lg font-bold text-[#19285f]">Cancelled Orders</h2>
    <p className="my-2 text-sm text-slate-600">{history.total_count} cancelled order{history.total_count === 1 ? '' : 's'} in the selected period.{history.total_count > history.items.length ? ` Showing the ${history.items.length} most recent.` : ''}</p>
    <div className={printMode ? 'staff-formal-table-wrap' : 'overflow-x-auto'}><table className="w-full text-left text-sm">
      <thead><tr>{['Order Reference','Customer','Cancelled At','Cancellation Reason', ...(showBranch ? ['Branch'] : [])].map(label => <th key={label} scope="col" className="p-2 font-semibold">{label}</th>)}</tr></thead>
      <tbody>{history.items.map(row => <tr key={row.order_id} className="border-t border-slate-200">
        <td className="p-2">{row.order_reference}</td><td className="p-2">{row.customer_display_name}</td>
        <td className="whitespace-nowrap p-2">{dateTime.format(new Date(row.closed_at))}</td><td className="p-2">{row.closure_reason}</td>
        {showBranch ? <td className="p-2">{row.branch_name}</td> : null}
      </tr>)}</tbody>
    </table></div>
  </section>
}
