import type { ReceiptReconciliation } from '../../lib/payments/reporting-classification'

const money = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
export function GrossReceiptNotice({ reconciliation, branches = [], branchName }: {
  reconciliation: ReceiptReconciliation | null; branches?: Array<{ id: string; name: string }>; branchName?: string
}) {
  if (!reconciliation) return <p role="status" className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">Legacy gross verified receipts are shown by payment date. The corrected financial classification is temporarily unavailable. These totals include cancelled-order and other reconciliation receipts and must not be treated as operating collections. Cancellation counts and corrected operational average order values are unavailable until the reporting update is applied. No automatic refund is issued.</p>
  const totals = reconciliation.totals
  return <section aria-label="Verified receipt reconciliation" className="mt-4 space-y-3 rounded-lg border border-slate-200 p-4 text-sm">
    <h2 className="font-bold text-[#19285f]">Verified Receipt Reconciliation</h2>
    <dl className="grid gap-3 sm:grid-cols-2">
      {[
        ['Operating Collections', totals.operating_collections], ['Cancelled-Order Receipts', totals.cancelled_order_receipts],
        ['Other Verified Receipts Requiring Reconciliation', totals.other_verified_receipts], ['Gross Verified Receipts', totals.gross_verified_receipts],
      ].map(([label, amount]) => <div key={label}><dt>{label}</dt><dd className="font-semibold">{money.format(Number(amount))}</dd></div>)}
    </dl>
    <p>Gross verified receipts equal operating collections plus cancelled-order receipts plus other verified receipts. Operating collections include successful, nonexceptional receipts on noncancelled orders; they do not establish profit or earned revenue. A later cancellation reclassifies its original receipts in historical reports without changing their payment dates.</p>
    <p>Operating receipts: {totals.operating_payment_count}. Cancelled-order receipts: {totals.cancelled_payment_count}. Other receipts: {totals.other_payment_count}. Gross receipt count: {totals.gross_payment_count}.</p>
    <p>Other receipts include open-order exceptional receipts ({money.format(totals.open_order_exceptional)}), submission-only exceptional receipts ({money.format(totals.submission_only_exceptional)}), and integrity exceptions ({money.format(totals.integrity_exception)}); {totals.integrity_exception_count} receipt(s) require association investigation.</p>
    <p>Cancelled Orders during the selected period: <strong>{reconciliation.cancellations_in_period}</strong>. Currently cancelled orders across all dates: <strong>{reconciliation.currently_cancelled_orders}</strong>. Historical Orders Received includes original intake. Cancellation does not automatically issue a refund.</p>
    <details open><summary className="cursor-pointer font-semibold">Receipt partitions by original payment date</summary>
      <div className="mt-2 overflow-x-auto"><table className="w-full text-left"><thead><tr>{['Branch','Payment Date','Method','Service','Order Type','Operating','Cancelled','Other','Gross'].map(label => <th key={label} className="p-2">{label}</th>)}</tr></thead>
        <tbody>{reconciliation.partitions.map((row, index) => <tr key={index} className="border-t border-slate-200">
          <td className="p-2">{branches.find(branch => branch.id === row.branch_id)?.name ?? branchName ?? row.branch_id}</td>
          <td className="p-2">{row.activity_date}</td><td className="p-2">{row.method.replaceAll('_', ' ')}</td>
          <td className="p-2">{row.service_code?.replaceAll('_', ' ') ?? 'Unallocated'}</td><td className="p-2">{row.order_type?.replaceAll('_', ' ') ?? 'Unallocated'}</td>
          {[row.operating_collections,row.cancelled_order_receipts,row.other_verified_receipts,row.gross_verified_receipts].map((amount, column) => <td key={column} className="p-2 tabular-nums">{money.format(amount)}</td>)}
        </tr>)}</tbody></table></div>
    </details>
  </section>
}
