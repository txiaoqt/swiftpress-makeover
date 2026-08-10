import Link from 'next/link'
import { notFound } from 'next/navigation'
import { CustomerHeader } from '../../../../components/layout/customer-header'
import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerDraftBranchSelectionPath,
} from '../../../../lib/order/registered-customer-submission'

type DraftHandoffPageProps = {
  params: Promise<{
    submissionId: string
  }>
}

export default async function DraftHandoffPage({
  params,
}: DraftHandoffPageProps) {
  await requireRegisteredCustomer()

  const { submissionId: routeSubmissionId } =
    await params
  const submissionId =
    normalizeRegisteredCustomerSubmissionId(
      routeSubmissionId,
    )

  if (!submissionId) {
    notFound()
  }

  return (
    <>
      <CustomerHeader showBranchLink={false} />

      <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
        <div className="mx-auto w-full max-w-2xl">
          <section
            aria-labelledby="draft-handoff-heading"
            className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
          >
            <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
              Order Setup
            </p>

            <h1
              id="draft-handoff-heading"
              className="mt-4 text-3xl font-bold tracking-tight text-slate-950"
            >
              Continue your order setup
            </h1>

            <p className="mt-3 text-sm leading-6 text-slate-600">
              This page carries the order-submission
              reference used for the next protected
              ordering steps. SwiftPress verifies
              access when a protected action is
              performed.
            </p>

            <div className="mt-8 rounded-xl border border-teal-200 bg-teal-50 p-5">
              <h2 className="text-lg font-semibold text-teal-950">
                Need a different branch?
              </h2>

              <p className="mt-2 text-sm leading-6 text-slate-700">
                If this order setup is available to
                your account and is still eligible
                for pre-upload changes, you may
                request another active branch.
              </p>

              <Link
                href={registeredCustomerDraftBranchSelectionPath(
                  submissionId,
                )}
                className="mt-4 inline-flex min-h-11 items-center justify-center rounded-lg border border-teal-300 bg-white px-4 py-2 text-sm font-semibold text-teal-800 outline-none transition hover:border-teal-500 hover:bg-teal-100 focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
              >
                Change order branch
              </Link>
            </div>

            <div className="mt-8 border-t border-slate-200 pt-6">
              <p className="text-sm leading-6 text-slate-600">
                Choosing another service starts a
                separate order setup.
              </p>

              <Link
                href="/order/new"
                className="mt-3 inline-flex rounded-md text-sm font-semibold text-teal-700 hover:text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
              >
                Choose another service
              </Link>
            </div>
          </section>
        </div>
      </main>
    </>
  )
}
