import { BulkOrderBadge } from '../../../../../components/order/bulk-order-badge'
import { consolidateCustomerPageCosts } from '../../../../../lib/order/customer-page-costs'
import { CustomerPageCostTable } from '../../../../../components/order/customer-page-cost-table'
import { TarpaulinReview } from './tarpaulin-review'
import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'

import { CustomerHeader } from '../../../../../components/layout/customer-branding-header'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { formatPhp, parseBookBindingCostPreview } from '../../../../../lib/order/registered-customer-book-binding-cost'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerConfigurationPath,
  registeredCustomerPaymentPath,
} from '../../../../../lib/order/registered-customer-submission'
import { ProceedButton } from './proceed-button'
import { parseBwCostPreview } from '../../../../../lib/order/registered-customer-bw-print'
import { CanonicalPdfPreview } from '../../../../../components/order/canonical-pdf-preview'
import { isDocxFileName } from '../../../../../lib/order/canonical-artifact'
import { parseColoredCostPreview } from '../../../../../lib/order/registered-customer-colored-print'
import { parsePhotoCostPreview } from '../../../../../lib/order/registered-customer-photo-print'
import { PhotoReview } from './photo-review'

export default async function OrderReviewPage({
  params,
}: {
  params: Promise<{ submissionId: string }>
}) {
  const { submissionId: routeId } = await params
  const submissionId = normalizeRegisteredCustomerSubmissionId(routeId)
  if (!submissionId) notFound()

  const { supabase } = await requireRegisteredCustomer()
  const serviceResponse = await supabase.rpc('get_registered_customer_review_service', { p_submission_id: submissionId })
  if (serviceResponse.error?.code === 'P0002') notFound()
  if (!serviceResponse.error && serviceResponse.data === 'tarpaulin_printing') return <TarpaulinReview submissionId={submissionId} />
  if (serviceResponse.error || !['bw_print', 'colored_print', 'book_binding', 'photo_print'].includes(String(serviceResponse.data))) throw new Error('SwiftPress could not resolve the reviewed order service')
  const serviceCode = serviceResponse.data as 'bw_print' | 'colored_print' | 'book_binding' | 'photo_print'
  const previewResponse = serviceCode === 'bw_print'
    ? await supabase.rpc('get_registered_customer_bw_print_cost_preview', { p_submission_id: submissionId })
    : serviceCode === 'colored_print'
      ? await supabase.rpc('get_registered_customer_colored_print_cost_preview', { p_submission_id: submissionId })
      : serviceCode === 'photo_print'
        ? await supabase.rpc('get_registered_customer_photo_print_cost_preview', { p_submission_id: submissionId })
        : await supabase.rpc('get_registered_customer_book_binding_cost_preview', { p_submission_id: submissionId })
  // A stale/missing quote is an editable-workspace recovery, never permission
  // to invent a price or bypass the authoritative service/ownership checks.
  if (previewResponse.error?.code === 'P0002') redirect(registeredCustomerConfigurationPath(submissionId))
  if (previewResponse.error) throw new Error('SwiftPress could not load the authoritative cost preview')
  const bwPreview = serviceCode === 'bw_print' ? parseBwCostPreview(previewResponse.data) : null
  const coloredPreview = serviceCode === 'colored_print' ? parseColoredCostPreview(previewResponse.data) : null
  const bookPreview = serviceCode === 'book_binding' ? parseBookBindingCostPreview(previewResponse.data) : null
  if (serviceCode === 'photo_print') {
    const photoPreview = parsePhotoCostPreview(previewResponse.data)
    if (!photoPreview) throw new Error('SwiftPress received an invalid Photo Print cost preview')
    return <PhotoReview preview={photoPreview} />
  }
  const preview = bwPreview ?? coloredPreview ?? bookPreview
  if (!preview) notFound()
  const isBwPrint = preview.service.code === 'bw_print'
  const isColoredPrint = preview.service.code === 'colored_print'

  const pageCosts = isBwPrint || isColoredPrint ? consolidateCustomerPageCosts(preview) : { state: 'legacy' as const }
  if (pageCosts.state === 'invalid') throw new Error('SwiftPress received inconsistent page costs')

  const isLocked = preview.status === 'payment_pending' && preview.is_locked
  const isEditable = preview.status === 'draft' && !preview.is_locked
  if (!isLocked && !isEditable) notFound()

  return (
    <>
      <CustomerHeader variant="order" showBranchLink={false} activeSubmissionId={isEditable ? submissionId : undefined} />
      <main className="min-h-screen bg-white px-5 py-8 sm:px-8 sm:py-12">
        <div className="mx-auto max-w-5xl">
          <Link href={isLocked ? registeredCustomerPaymentPath(submissionId) : registeredCustomerConfigurationPath(submissionId)} className="inline-flex min-h-11 items-center text-sm font-semibold text-[#315fdc] hover:underline">
            <span aria-hidden="true" className="mr-2">←</span> {isLocked ? 'Return to Payment' : 'Return to Configuration'}
          </Link>

          <header className="mt-5 text-center">
            <p className="text-sm font-bold uppercase tracking-[0.18em] text-teal-700">{isLocked ? 'Accepted order summary' : 'Review before payment'}</p>
            <h1 className="mt-3 text-4xl font-bold text-[#19285f]">Cost Breakdown</h1><div className="mt-3"><BulkOrderBadge type="registered" service={preview.service.code} quantity={preview.quantity}/></div>
            <p className="mt-3 text-lg text-slate-700">{isLocked ? 'This authoritative summary is locked and read-only while payment is pending.' : 'Confirm the authoritative details calculated for your order.'}</p>
          </header>

          {isLocked ? <p role="status" className="mt-6 rounded-xl border border-blue-200 bg-blue-50 p-4 text-center font-semibold text-blue-950">Configuration, files, analysis, cost items, and total were accepted when you proceeded and can no longer be changed.</p> : null}

          <section className="mt-8 overflow-hidden rounded-lg border border-slate-200 bg-white shadow-sm">
            <div className={`grid gap-px bg-slate-200 sm:grid-cols-2 ${isColoredPrint ? 'md:grid-cols-3 lg:grid-cols-5' : 'lg:grid-cols-4'}`}>
              {[
                ['Branch', preview.branch.name],
                ['Service', preview.service.display_name],
                ['Paper Size', preview.paper_size.toUpperCase()],
                ...(isColoredPrint ? [['Paper Stock', coloredPreview?.paper_stock_display_name ?? 'Standard Bond']] : []),
                ['Copies', String(preview.quantity)],
              ].map(([label, value]) => (
                <div
                  key={label}
                  className={`bg-[#edf0ff] p-5 ${isColoredPrint && label === 'Paper Stock' ? 'md:col-span-2 lg:col-span-1' : ''} ${isColoredPrint && label === 'Copies' ? 'sm:col-span-2 md:col-span-1' : ''}`}
                >
                  <p className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</p>
                  <p className="mt-2 font-bold text-[#19285f]">{value}</p>
                </div>
              ))}
            </div>

            <div className="p-5 sm:p-7">
              <h2 className="text-xl font-bold text-[#19285f]">Uploaded Documents</h2>
              <div className="mt-4 space-y-3">
                {preview.files.map((file) => (
                  <div key={file.id} className="flex items-start gap-3 rounded-lg border border-slate-300 bg-white p-4">
                    <span aria-hidden="true" className="grid size-10 shrink-0 place-items-center rounded-lg bg-blue-50 text-[#315fdc]">
                      <svg viewBox="0 0 24 24" fill="none" className="size-5" stroke="currentColor" strokeWidth="1.8">
                        <path d="M6 3.5h8l4 4v13H6v-17Z" strokeLinejoin="round" />
                        <path d="M14 3.5v4h4M9 12h6M9 15.5h6" strokeLinecap="round" strokeLinejoin="round" />
                      </svg>
                    </span>
                    <div className="min-w-0 flex-1">
                      <p className="break-words font-semibold text-slate-950">{file.original_file_name}</p>
                      <p className="mt-1 text-sm text-slate-600">{file.page_count} {file.page_count === 1 ? 'page' : 'pages'}</p>
                    </div>
                  </div>
                ))}
              </div>
              {preview.files.map((file) => <CanonicalPdfPreview key={file.id} fileId={file.id} fileName={file.original_file_name} isDocx={isDocxFileName(file.original_file_name)} showDisplayFileName={false} customerHelperText="Review the final document that will be used for printing." />)}

              <h2 className="mt-8 text-xl font-bold text-[#19285f]">Itemized Cost</h2>
              {pageCosts.state === 'consolidated' ? <CustomerPageCostTable costs={pageCosts} /> : <div className="mt-4 overflow-x-auto rounded-lg border border-slate-200">
                <table className="w-full min-w-[620px] text-left text-sm">
                  <thead className="bg-[#c7d4ff] text-xs uppercase tracking-wide text-[#19285f]">
                    <tr><th className="px-4 py-3">Description</th><th className="px-4 py-3 text-right">Quantity</th><th className="px-4 py-3 text-right">Unit</th><th className="px-4 py-3 text-right">Amount</th></tr>
                  </thead>
                  <tbody className="divide-y divide-slate-200">
                    {preview.cost_items.map((item) => (
                      <tr key={item.id}>
                        <td className="px-4 py-3 font-medium text-slate-900">{item.description}</td>
                        <td className="px-4 py-3 text-right text-slate-700">{item.quantity}</td>
                        <td className="px-4 py-3 text-right text-slate-700">{formatPhp(item.unit_amount)}</td>
                        <td className="px-4 py-3 text-right font-bold text-[#19285f]">{formatPhp(item.line_amount)}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>}

              {preview.uses_provisional_configuration ? (
                <p className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">This order uses approved provisional {isBwPrint ? 'B&W Print' : isColoredPrint ? 'Colored Print' : 'Book Binding'} configuration. The accepted amount will be preserved when you proceed.</p>
              ) : null}

              <div className="mt-6 flex items-center justify-between border-t border-slate-200 px-4 pt-5 text-xl font-bold text-[#19285f]">
                <span>Total Amount</span><span>{formatPhp(preview.total_amount)}</span>
              </div>
            </div>
          </section>

          <div className="mx-auto mt-4 w-full max-w-xl">
            {isLocked ? <Link href={registeredCustomerPaymentPath(submissionId)} className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold !text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Return to Payment</Link> : <ProceedButton submissionId={submissionId} serviceCode={serviceCode} />}
          </div>
        </div>
      </main>
    </>
  )
}
