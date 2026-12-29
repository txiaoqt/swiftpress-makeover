import { BulkOrderBadge } from '../../../../../components/order/bulk-order-badge'
import Link from '@/web/link'

import { CustomerHeader } from '../../../../../components/layout/customer-branding-header'
import { ActiveOrderExit } from '../../../../../components/order/active-order-exit'
import { SecureArtifactPreview } from '../../../../../components/order/secure-artifact-preview'
import { TarpaulinInstructions } from '../../../../../components/order/tarpaulin-instructions'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { DOCX_CANONICAL_WARNING } from '../../../../../lib/order/canonical-artifact'
import { formatPhp } from '../../../../../lib/order/registered-customer-book-binding-cost'
import {
  registeredCustomerConfigurationPath,
  registeredCustomerDraftPath,
  registeredCustomerPaymentPath,
} from '../../../../../lib/order/registered-customer-submission'
import { parseTarpaulinCost } from '../../../../../lib/order/registered-customer-tarpaulin'
import { ProceedButton } from './proceed-button'

export async function TarpaulinReview({ submissionId }: { submissionId: string }) {
  const { supabase } = await requireRegisteredCustomer()
  const result = await supabase.rpc('get_registered_customer_tarpaulin_cost_preview', { p_submission_id: submissionId })
  const cost = result.error ? null : parseTarpaulinCost(result.data)
  if (!cost || cost.submission_id !== submissionId) throw new Error('SwiftPress could not load the Tarpaulin cost preview.')
  const file = cost.files[0]

  return <>
    <CustomerHeader variant="order" showBranchLink={false} activeSubmissionId={cost.is_locked ? undefined : submissionId} />
    <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10"><div className="mx-auto w-full max-w-5xl">
      {!cost.is_locked ? <nav aria-label="Order setup breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-slate-600">
        <ActiveOrderExit submissionId={submissionId} kind="main" className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2" />
        <span aria-hidden="true">/</span>
        <Link href={registeredCustomerDraftPath(submissionId)} className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Upload</Link>
        <span aria-hidden="true">/</span>
        <Link href={registeredCustomerConfigurationPath(submissionId)} className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Configuration</Link>
        <span aria-hidden="true">/</span>
        <span aria-current="page" className="font-semibold text-slate-900">Review</span>
      </nav> : null}

      <Link href={cost.is_locked ? registeredCustomerPaymentPath(submissionId) : registeredCustomerConfigurationPath(submissionId)} className="mt-8 inline-flex min-h-11 items-center rounded-lg px-2 text-sm font-semibold text-[#315fdc] outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">
        <span aria-hidden="true" className="mr-2">←</span>{cost.is_locked ? 'Back to Payment' : 'Back to Configuration'}
      </Link>

      <header className="mt-5 text-center"><BulkOrderBadge type="registered" service="tarpaulin_printing" quantity={cost.configuration.quantity}/>
        <ol aria-label="Order setup progress" className="mx-auto flex max-w-md items-center">
          <li className="flex flex-1 items-center"><span className="flex size-8 items-center justify-center rounded-full bg-[#243b81] text-sm font-bold text-white">1</span><span className="h-1 flex-1 bg-[#243b81]" /></li>
          <li className="flex flex-1 items-center"><span className="flex size-8 items-center justify-center rounded-full bg-[#243b81] text-sm font-bold text-white">2</span><span className="h-1 flex-1 bg-[#243b81]" /></li>
          <li aria-current="step"><span className="flex size-8 items-center justify-center rounded-full bg-teal-700 text-sm font-bold text-white">3</span></li>
        </ol>
        <h1 className="mt-7 text-4xl font-bold tracking-tight text-[#19285f]">Review</h1>
        <p className="mt-3 text-lg text-slate-700">Review your Tarpaulin Printing order before payment.</p>
      </header>

      <section className="mt-8 rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
        <section aria-labelledby="tarpaulin-order-details-heading">
          <h2 id="tarpaulin-order-details-heading" className="text-2xl font-bold text-[#19285f]">Order Details</h2>
          <p className="mt-2 text-sm leading-6 text-slate-600">Please check the details of your tarpaulin order.</p>
          <div className="mt-5 rounded-lg border border-blue-100 bg-blue-50/60 p-4 sm:p-5">
            <TarpaulinInstructions configuration={cost.configuration} />
          </div>
        </section>

        <section className="mt-7 border-t border-slate-200 pt-7" aria-labelledby="accepted-artwork-heading">
          <h2 id="accepted-artwork-heading" className="text-2xl font-bold text-[#19285f]">Accepted source artwork</h2>
          <p className="mt-2 text-sm leading-6 text-slate-600">This is the exact file that will be used for production.</p>
          <p className="mt-5 break-words font-semibold text-slate-950">{file.original_file_name}</p>
          {file.extension === 'docx' ? <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">{DOCX_CANONICAL_WARNING}</p> : null}
          <SecureArtifactPreview fileId={file.file_id} fileName={file.original_file_name} mimeType={file.canonical_mime_type} centeredOpenAction />
        </section>

        <section className="mt-7 border-t border-slate-200 pt-7" aria-labelledby="tarpaulin-cost-heading">
          <h2 id="tarpaulin-cost-heading" className="text-2xl font-bold text-[#19285f]">Cost Breakdown</h2>
          <p className="mt-2 text-sm leading-6 text-slate-600">Here is the itemized cost for your tarpaulin order.</p>
          <div className="mt-5 overflow-x-auto rounded-lg border border-slate-200">
            <table className="w-full min-w-[600px] text-left text-sm">
              <thead className="bg-[#c7d4ff] text-xs uppercase text-[#19285f]"><tr><th className="px-4 py-3">Item</th><th className="px-4 py-3 text-right">Units</th><th className="px-4 py-3 text-right">Unit price</th><th className="px-4 py-3 text-right">Amount</th></tr></thead>
              <tbody className="divide-y divide-slate-200">{cost.cost_items.map((item) => <tr key={item.id}><td className="px-4 py-4 text-slate-900">{item.description}</td><td className="px-4 py-4 text-right text-slate-700">{item.quantity}</td><td className="px-4 py-4 text-right text-slate-700">{formatPhp(item.unit_amount)}</td><td className="px-4 py-4 text-right font-bold text-slate-950">{formatPhp(item.line_amount)}</td></tr>)}</tbody>
            </table>
          </div>
          <div className="mt-6 flex items-center justify-between gap-4 border-t border-slate-200 pt-5 text-xl font-bold text-[#19285f]"><span>Total Amount</span><span className="text-right">{formatPhp(cost.total_amount)}</span></div>
          <p className="mt-4 text-sm leading-6 text-slate-600">{cost.configuration.layout_design ? `Awaiting customer approval of revised artwork. Production window: ${cost.production_window.minimum_seconds / 86400}–${cost.production_window.maximum_seconds / 86400} calendar days after approval.` : `Production window: ${cost.production_window.minimum_seconds / 86400} calendar day(s) after payment confirmation.`}</p>
        </section>
      </section>

      <div className="mx-auto mt-4 flex w-full max-w-xl flex-col gap-3">
        {cost.is_locked
          ? <Link href={registeredCustomerPaymentPath(submissionId)} className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold !text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Continue to Payment</Link>
          : <><ProceedButton submissionId={submissionId} serviceCode="tarpaulin_printing" /><ActiveOrderExit submissionId={submissionId} kind="cancel" label="Cancel" className="flex min-h-11 w-full items-center justify-center rounded-lg border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 outline-none transition-colors hover:border-red-300 hover:bg-red-50 hover:text-red-700 active:border-red-400 active:bg-red-100 active:text-red-800 focus-visible:border-red-400 focus-visible:bg-red-50 focus-visible:text-red-700 focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2" /></>}
      </div>
    </div></main>
  </>
}
