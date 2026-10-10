import type { CustomerPageCosts } from '../../lib/order/customer-page-costs'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'

export function CustomerPageCostTable({ costs }: { costs: Extract<CustomerPageCosts, { state: 'consolidated' }> }) {
  return <div className="mt-4 space-y-5">
    {costs.files.map(file => <div key={file.id} className="overflow-hidden rounded-xl border border-slate-200">
      <h3 className="break-words bg-slate-50 px-4 py-3 font-semibold text-[#19285f]">{file.name}</h3>
      <div className="overflow-x-auto"><table className="w-full min-w-[360px] text-left text-sm">
        <caption className="sr-only">Page costs for {file.name}</caption>
        <thead className="bg-[#c7d4ff] text-xs uppercase tracking-wide text-[#19285f]"><tr>
          <th scope="col" className="px-4 py-3">Description</th><th scope="col" className="px-4 py-3 text-right">Quantity</th><th scope="col" className="px-4 py-3 text-right">Amount</th>
        </tr></thead>
        <tbody className="divide-y divide-slate-200">{file.pages.map(page => <tr key={page.pageNumber}>
          <th scope="row" className="px-4 py-3 font-medium text-slate-900">{page.description}</th><td className="px-4 py-3 text-right text-slate-700">{page.quantity}</td><td className="px-4 py-3 text-right font-bold text-[#19285f]">{formatPhp(page.amountCentavos / 100)}</td>
        </tr>)}</tbody>
      </table></div>
    </div>)}
    {costs.otherCharges.length > 0 ? <section><h3 className="font-bold text-[#19285f]">Other Charges</h3>
      <div className="mt-3 divide-y rounded-xl border border-slate-200">{costs.otherCharges.map(item => <div key={item.id} className="flex justify-between gap-4 p-4"><span>{item.description} × {item.quantity}</span><strong>{formatPhp(item.amountCentavos / 100)}</strong></div>)}</div>
    </section> : null}
  </div>
}
