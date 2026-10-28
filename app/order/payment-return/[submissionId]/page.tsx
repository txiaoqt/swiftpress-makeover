import { notFound, redirect } from 'next/navigation'

import { CustomerHeader } from '../../../../components/layout/customer-branding-header'
import { normalizeRegisteredCustomerSubmissionId } from '../../../../lib/order/registered-customer-submission'
import { readRegisteredCustomerPaymentState } from '../../draft/[submissionId]/payment/actions'
import { PaymentPanel } from '../../draft/[submissionId]/payment/payment-panel'

// Outside /order/draft: webhook conversion must not prevent verification.
export default async function PaymentReturnPage({
  params,
}: {
  params: Promise<{ submissionId: string }>
}) {
  const { submissionId: routeId } = await params
  const submissionId = normalizeRegisteredCustomerSubmissionId(routeId)
  if (!submissionId) notFound()

  // This reader authenticates the active customer and authorizes ownership in SQL.
  // A provider URL parameter is never evidence of a successful payment.
  const state = await readRegisteredCustomerPaymentState(submissionId)
  if (!state) notFound()
  if (state.orderId) redirect(`/orders/${state.orderId}?confirmed=1`)

  return (
    <>
      <CustomerHeader variant="order" showBranchLink={false} />
      <main className="min-h-screen bg-white px-5 py-8 sm:px-8 sm:py-12">
        <div className="mx-auto max-w-5xl">
          <h1 className="text-center text-4xl font-bold text-[#19285f]">Payment verification</h1>
          <PaymentPanel submissionId={submissionId} initialState={state} returnedFromPayMongo />
        </div>
      </main>
    </>
  )
}
