import { CustomerPageCostTable } from './customer-page-cost-table'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
import type { CustomerPageCosts } from '../../lib/order/customer-page-costs'

type Lines = {
  total_amount: number
  cost_items: Array<{ id: number; description: string; quantity: number; unit_amount: number; line_amount: number }>
}
export function ItemizedLines({ quote, pageCosts }: { quote: Lines; pageCosts: CustomerPageCosts }) {
  return <>
    {pageCosts.state === 'consolidated' ? <CustomerPageCostTable costs={pageCosts} /> : <div className="overflow-x-auto"><table className="w-full text-left text-xs sm:text-sm"><thead className="bg-[#c7d4ff] text-[11px] uppercase text-[#19285f]"><tr><th className="p-3">Description</th><th className="p-3 text-right">Quantity</th><th className="p-3 text-right">Amount</th></tr></thead><tbody className="divide-y divide-slate-200">{quote.cost_items.map(item => <tr key={item.id}><td className="break-words p-3 font-medium text-[#19285f]">{item.description}<span className="mt-1 block text-xs font-normal text-slate-500">{formatPhp(item.unit_amount)} per unit</span></td><td className="p-3 text-right">{item.quantity}</td><td className="p-3 text-right font-bold text-[#19285f]">{formatPhp(item.line_amount)}</td></tr>)}</tbody></table></div>}
    <div className="mt-5 flex justify-between gap-3 border-t border-slate-200 pt-5 text-xl font-bold text-[#19285f]"><span>Total Amount</span><span>{formatPhp(quote.total_amount)}</span></div>
  </>
}
