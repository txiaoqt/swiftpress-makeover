import Link from 'next/link'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { CustomerHeader } from '../../../../../components/layout/customer-header'
import { SecureArtifactPreview } from '../../../../../components/order/secure-artifact-preview'
import { TarpaulinInstructions } from '../../../../../components/order/tarpaulin-instructions'
import { parseTarpaulinCost } from '../../../../../lib/order/registered-customer-tarpaulin'
import { DOCX_CANONICAL_WARNING } from '../../../../../lib/order/canonical-artifact'
import { formatPhp } from '../../../../../lib/order/registered-customer-book-binding-cost'
import { ProceedButton } from './proceed-button'

export async function TarpaulinReview({ submissionId }: { submissionId: string }) {
  const { supabase } = await requireRegisteredCustomer()
  const result = await supabase.rpc('get_registered_customer_tarpaulin_cost_preview', { p_submission_id: submissionId })
  const cost = result.error ? null : parseTarpaulinCost(result.data)
  if (!cost || cost.submission_id !== submissionId) throw new Error('SwiftPress could not load the Tarpaulin cost preview.')
  const file = cost.files[0]
  return <><CustomerHeader showBranchLink={false} activeSubmissionId={cost.is_locked ? undefined : submissionId} />
    <main className="mx-auto min-h-screen max-w-5xl space-y-6 px-5 py-8 sm:px-8">
      <Link href={`/order/draft/${submissionId}/${cost.is_locked ? 'payment' : 'configuration'}`} className="inline-flex min-h-11 items-center font-semibold text-blue-700">{cost.is_locked ? 'Return to Payment' : 'Return to Configuration'}</Link>
      <header><h1 className="text-3xl font-bold text-[#19285f]">Review Tarpaulin Order</h1><p className="mt-3 text-slate-600">{cost.branch.name} · {cost.is_locked ? 'Accepted configuration and price are locked.' : 'Review your exact artwork, production instructions, and authoritative price.'}</p></header>
      <section className="rounded-2xl border border-slate-200 p-5 sm:p-7"><TarpaulinInstructions configuration={cost.configuration} /></section>
      <section className="rounded-2xl border border-slate-200 p-5 sm:p-7"><h2 className="text-xl font-bold text-[#19285f]">Accepted source artwork</h2><p className="mt-2 break-words">{file.original_file_name}</p>
        {file.extension === 'docx' ? <p className="mt-3 rounded-xl bg-amber-50 p-4 text-sm">{DOCX_CANONICAL_WARNING}</p> : null}
        <SecureArtifactPreview fileId={file.file_id} fileName={file.original_file_name} mimeType={file.canonical_mime_type} />
      </section>
      <section className="overflow-hidden rounded-2xl border border-slate-200 p-5 sm:p-7"><h2 className="text-xl font-bold text-[#19285f]">Cost Breakdown</h2>
        <div className="mt-4 overflow-x-auto"><table className="w-full text-left text-sm"><thead><tr className="border-b"><th className="py-3">Item</th><th>Units</th><th>Unit price</th><th className="text-right">Amount</th></tr></thead><tbody>{cost.cost_items.map((i) => <tr key={i.id} className="border-b"><td className="py-3 pr-3">{i.description}</td><td>{i.quantity}</td><td>{formatPhp(i.unit_amount)}</td><td className="text-right">{formatPhp(i.line_amount)}</td></tr>)}</tbody></table></div>
        <p className="mt-5 text-right text-2xl font-bold text-[#19285f]">Total: {formatPhp(cost.total_amount)}</p>
        <p className="mt-4 text-sm text-slate-600">{cost.configuration.layout_design ? `Awaiting customer approval of revised artwork. Production window: ${cost.production_window.minimum_seconds / 86400}–${cost.production_window.maximum_seconds / 86400} calendar days after approval.` : `Production window: ${cost.production_window.minimum_seconds / 86400} calendar day(s) after payment confirmation.`}</p>
      </section>
      {cost.is_locked ? <Link href={`/order/draft/${submissionId}/payment`} className="inline-flex min-h-12 items-center rounded-xl bg-[#4774f6] px-5 font-semibold text-white">Continue to Payment</Link> : <ProceedButton submissionId={submissionId} serviceCode="tarpaulin_printing" />}
    </main></>
}
