import Link from 'next/link'
import { notFound } from 'next/navigation'
import { CustomerHeader } from '../../components/layout/customer-header'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { getSelectedBranchId } from '../../lib/auth/selected-branch'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerDraftPath,
} from '../../lib/order/registered-customer-submission'
import { BranchSelectionForm } from './branch-selection-form'

type PublicBranch = {
  id: string
  name: string
  address: string
}

type BranchSelectionPageProps = {
  searchParams: Promise<{
    submissionId?: string | string[]
  }>
}

export default async function BranchSelectionPage({
  searchParams,
}: BranchSelectionPageProps) {
  const { supabase } =
    await requireRegisteredCustomer()

  const query = await searchParams
  const submissionParameterPresent =
    query.submissionId !== undefined
  const submissionId =
    normalizeRegisteredCustomerSubmissionId(
      query.submissionId,
    )

  if (
    submissionParameterPresent &&
    !submissionId
  ) {
    notFound()
  }

  const selectedBranchId =
    await getSelectedBranchId()

  const {
    data,
    error,
  } = await supabase
    .from('public_active_branches')
    .select('id, name, address')
    .order('name', {
      ascending: true,
    })

  if (error) {
    return (
      <>
        <CustomerHeader
          showBranchLink={false}
        />

        <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
          <div className="mx-auto w-full max-w-xl">
            <section className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8">
              <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
                SwiftPress
              </p>

              <h1 className="mt-4 text-2xl font-bold tracking-tight text-slate-950">
                Branches are temporarily unavailable
              </h1>

              <p className="mt-4 text-sm leading-6 text-slate-600">
                SwiftPress could not load the active
                branch list. Please try again.
              </p>

              <Link
                href="/"
                className="mt-6 inline-flex min-h-12 items-center justify-center rounded-xl bg-teal-800 px-5 py-3 font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"
              >
                Return home
              </Link>
            </section>
          </div>
        </main>
      </>
    )
  }

  const branches =
    (data ?? []) as PublicBranch[]

  const selectedBranch =
    selectedBranchId
      ? branches.find(
          (branch) =>
            branch.id === selectedBranchId,
        ) ?? null
      : null

  return (
    <>
      <CustomerHeader
        showBranchLink={false}
      />

      <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
        <div className="mx-auto w-full max-w-2xl">
          <section
            aria-labelledby="branch-selection-heading"
            className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
          >
            <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
              Registered Customer
            </p>

            <h1
              id="branch-selection-heading"
              className="mt-4 text-3xl font-bold tracking-tight text-slate-950"
            >
              Select your SwiftPress branch
            </h1>

            <p className="mt-3 text-sm leading-6 text-slate-600">
              {submissionId
                ? 'Choose an active branch for this order setup. SwiftPress will perform the protected branch change before updating your current session branch.'
                : 'Choose an active branch for your current ordering session. You may change this choice before your first file upload.'}
            </p>

            {selectedBranch ? (
              <div
                role="status"
                className="mt-6 rounded-xl border border-teal-200 bg-teal-50 p-4"
              >
                <p className="text-sm font-semibold text-teal-950">
                  {submissionId
                    ? 'Current session branch'
                    : 'Current branch'}
                </p>

                <p className="mt-2 font-semibold text-slate-950">
                  {selectedBranch.name}
                </p>

                <p className="mt-1 text-sm leading-6 text-slate-700">
                  {selectedBranch.address}
                </p>

                {submissionId ? (
                  <p className="mt-3 text-sm leading-6 text-slate-700">
                    This is your current
                    ordering-session branch.
                    SwiftPress is not presenting it
                    as the stored branch of this
                    order setup.
                  </p>
                ) : null}
              </div>
            ) : null}

            {branches.length > 0 ? (
              <BranchSelectionForm
                branches={branches}
                selectedBranchId={
                  submissionId
                    ? null
                    : selectedBranch?.id ?? null
                }
                submissionId={submissionId}
              />
            ) : (
              <div className="mt-8 rounded-xl border border-slate-200 bg-slate-50 p-5">
                <p className="font-semibold text-slate-950">
                  No active branches are available
                </p>

                <p className="mt-2 text-sm leading-6 text-slate-600">
                  Please try again later.
                </p>
              </div>
            )}

            <div className="mt-8 border-t border-slate-200 pt-6">
              <Link
                href={
                  submissionId
                    ? registeredCustomerDraftPath(
                        submissionId,
                      )
                    : '/'
                }
                className="rounded-md text-sm font-semibold text-teal-700 hover:text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
              >
                {submissionId
                  ? 'Return to order setup'
                  : 'Return to home'}
              </Link>
            </div>
          </section>
        </div>
      </main>
    </>
  )
}
