import Link from '@/web/link'
import { notFound, redirect } from '@/web/nav'

import { CustomerHeader } from '../../../../../components/layout/customer-branding-header'
import { normalizeRegisteredCustomerSubmissionId, registeredCustomerReviewPath } from '../../../../../lib/order/registered-customer-submission'
import { readRegisteredCustomerPaymentState } from './actions'
import { PaymentPanel } from './payment-panel'

export default async function PaymentPage({
  params,
  searchParams,
}: {
  params: Promise<{ submissionId: string }>
  searchParams: Promise<{ returned?: string }>
}) {
  const { submissionId: routeId } = await params
  const query = await searchParams
  const submissionId = normalizeRegisteredCustomerSubmissionId(routeId)
  if (!submissionId) notFound()
  const state = await readRegisteredCustomerPaymentState(submissionId)
  if (!state) notFound()
  if (state.orderId) redirect(`/orders/${state.orderId}?confirmed=1`)

  return (
    <>
      <CustomerHeader variant="order" showBranchLink={false} />
      <main className="min-h-screen bg-white px-5 py-8 sm:px-8 sm:py-12">
        <div className="mx-auto max-w-5xl">
          <Link href={registeredCustomerReviewPath(submissionId)} className="inline-flex min-h-11 items-center text-sm font-semibold text-[#315fdc] hover:underline"><span aria-hidden="true" className="mr-2">←</span> View Cost Summary</Link>
          <header className="mt-5 text-center">
            <p className="text-sm font-bold uppercase tracking-[0.18em] text-teal-700">Step 3 of 3</p>
            <h1 className="mt-3 text-4xl font-bold text-[#19285f]">Payment</h1>
            <p className="mt-3 text-lg text-slate-700">Complete your payment using GCash.</p>
          </header>
          <PaymentPanel key={submissionId} submissionId={submissionId} initialState={state} returnedFromPayMongo={query.returned === 'success'} />
        </div>
      </main>
    </>
  )
}
