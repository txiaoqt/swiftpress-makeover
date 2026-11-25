import type { FinancialState } from '../../lib/payments/mr08-financial-state'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
import { BulkOrderBadge } from './bulk-order-badge'
import { formatFinancialTime } from '../../lib/payments/financial-display'
export function FinancialSummary({state,routineStaff=false}: {state:FinancialState;routineStaff?:boolean}) {
 return <section className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
  <div className="flex flex-wrap items-center gap-3"><h2 className="text-xl font-bold text-[#19285f]">Payment and settlement</h2><BulkOrderBadge eligible={state.bulk_eligible}/></div>
  {state.arrangement==='installments' && state.settled ? <p role="status" className="mt-4 rounded-lg bg-blue-50 p-3 text-[#19285f]"><strong>REMAINING BALANCE FULLY PAID</strong></p>:null}
  <dl className="mt-4 grid gap-3 sm:grid-cols-2">
   {[['Full locked amount',formatPhp(state.total_centavos/100)],['Payment arrangement',state.arrangement==='installments'?'50% down payment, 50% balance':'100% upfront'],
    ['Verified down payment',formatPhp(state.deposit_paid_centavos/100)],['Verified total paid',formatPhp(state.paid_centavos/100)],
    [state.closed_at?'Unpaid at Cancellation — Not Collectible Through This Order':'Remaining balance',formatPhp(state.remaining_centavos/100)],['Settlement',state.closed_at?'Cancelled — financial reconciliation required':state.settled?'Fully settled':'Awaiting payment']].map(([label,text])=><div key={label}><dt className="text-sm text-slate-500">{label}</dt><dd className="font-semibold text-slate-950">{text}</dd></div>)}
  </dl>
  {state.closed_at ? <p role="status" className="mt-4 rounded-lg bg-red-50 p-3 font-semibold text-red-950">Cancelled — Not Fulfilled. Cancelled At: {formatFinancialTime(state.closed_at)}. No further production, collection or claiming is available. {state.closure_reason ? <>Cancellation Reason: {state.closure_reason}</> : <>Legacy approval reference: {state.closure_approval_reference}</>}</p> : state.remaining_centavos>0 && state.arrangement==='installments' ? <p className="mt-4 text-sm text-slate-700">The complete remaining balance is due when Ready for Claiming. Pay through online GCash, or cash or GCash at your assigned branch. Claim credentials become available after full settlement.</p> : null}
  {state.excess_centavos>0 ? <p role="status" className="mt-4 rounded-lg border border-amber-300 bg-amber-50 p-3 text-amber-950">Excess collection: {formatPhp(state.excess_centavos/100)}. Further collection is blocked. Staff must resolve this externally; no automatic refund is issued. Legitimate full settlement still permits claiming for an open order.</p> : null}
  {!routineStaff && state.unsafe_attempts && !state.collection_blocked ? <p className="mt-3 text-sm text-slate-700">Earlier PayMongo attempts require documented resolution before switching arrangement, opening a different installment checkout or closure. You may resume an existing checkout.</p> : null}
  {state.receipts.length ? <details className="mt-4 text-sm"><summary className="order-disclosure cursor-pointer min-h-11 py-3 pr-3 font-semibold">Verified receipts</summary><ul className="mt-2 space-y-2">{state.receipts.map(r=><li key={r.id} className="rounded-lg bg-slate-50 p-3">{r.exceptional?'Excess receipt':r.kind==='deposit'?'Down payment':r.kind==='balance'?'Balance':'Full payment'}: {formatPhp(r.amount_centavos/100)} via {r.method.replaceAll('_',' ')} on {formatFinancialTime(r.paid_at)}{!routineStaff && r.provider_payment_id ? <span className="block break-all text-xs text-slate-500">Provider receipt: {r.provider_payment_id}</span>:null}</li>)}</ul></details>:null}
 </section>
}
