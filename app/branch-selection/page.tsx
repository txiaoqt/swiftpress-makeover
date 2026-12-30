import { Suspense } from 'react'
import { createPublicClient } from '../../lib/supabase/public'
import { parseNotificationSnapshot } from '../../lib/notifications/types'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import Link from '@/web/link'
import { notFound } from '@/web/nav'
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

type Customer = Awaited<ReturnType<typeof requireRegisteredCustomer>>

async function BranchHeader({ customer, shopName }: { customer: Customer; shopName: string }) {
  const { data, error } = await customer.supabase.rpc('get_my_notifications', { p_limit: 20 })
  const notifications = error
    ? { status: error.code === 'PGRST202' || error.code === '42883' ? 'missing' as const : 'error' as const, notifications: [], unreadCount: 0 }
    : parseNotificationSnapshot(data, 'customer', 20)
  return <CustomerHeader shopName={shopName} showBranchLink={false}
    notificationProfileId={customer.customerId} notifications={notifications} />
}

export default async function BranchSelectionPage({ searchParams }: BranchSelectionPageProps) {
  // The public list can load alongside authorization. Never expose the form
  // until customer identity, recovery state and the selected branch are known.
  const [{ shop_name: shopName }, customer, query, selectedBranchId, { data, error }] = await Promise.all([
    getPublicShopBranding(), requireRegisteredCustomer(), searchParams, getSelectedBranchId(),
    createPublicClient().from('public_active_branches').select('id, name, address').order('name', { ascending: true }),
  ])
  const header = (
    <Suspense fallback={<CustomerHeader shopName={shopName} showBranchLink={false} />}>
      <BranchHeader customer={customer} shopName={shopName} />
    </Suspense>
  )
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

  if (error) {
    return (
      <div className="font-inter">
        {header}

        <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8 sm:py-10">
          <div className="mx-auto w-full max-w-xl">
            <section role="alert" className="rounded-lg border border-amber-300 bg-amber-50 p-5 text-amber-950 shadow-sm sm:p-7">
              <p className="text-sm font-semibold uppercase tracking-[0.14em] text-amber-950">
                {shopName}
              </p>

              <h1 className="mt-3 text-2xl font-bold tracking-tight text-slate-950">
                Branches are temporarily unavailable
              </h1>

              <p className="mt-3 text-sm leading-6 text-slate-600">
                {shopName} could not load the active
                branch list. Please try again.
              </p>

              <Link
                href="/"
                className="mt-5 inline-flex min-h-11 items-center justify-center rounded-lg bg-blue-950 px-5 py-2.5 font-semibold text-white outline-none transition-colors hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
              >
                Return home
              </Link>
            </section>
          </div>
        </main>
      </div>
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
    <div className="font-inter">
      {header}

      <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8 sm:py-12">
        <div className="mx-auto w-full max-w-2xl">
          {!submissionId ? (
            <Link
              href="/"
              className="mb-4 inline-flex min-h-10 items-center gap-1.5 rounded-md px-2 text-sm font-semibold text-slate-700 outline-none transition-colors hover:text-blue-600 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2"
            >
              <span aria-hidden="true">←</span>
              Back to Home
            </Link>
          ) : null}

          <section
            aria-labelledby="branch-selection-heading"
            className="rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-8"
          >
            <h1
              id="branch-selection-heading"
              className="text-2xl font-bold tracking-tight text-slate-950 sm:text-3xl"
            >
              {submissionId
                ? `Select your ${shopName} branch`
                : 'Select a branch'}
            </h1>

            <p className="mt-2 max-w-xl text-sm leading-6 text-slate-600">
              {submissionId
                ? `Choose an active branch for this order setup. ${shopName} will perform the protected branch change before updating your current session branch.`
                : 'Choose where your order will be processed. You can change branches before uploading your first file.'}
            </p>

            {selectedBranch ? (
              <div
                role="status"
                className="mt-6 rounded-lg border border-blue-200 bg-blue-50 p-4"
              >
                <p className="text-sm font-semibold text-blue-950">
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
                    {shopName} is not presenting it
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
              <div className="mt-6 rounded-lg border border-slate-200 bg-slate-50 p-4">
                <p className="font-semibold text-slate-950">
                  No active branches are available
                </p>

                <p className="mt-2 text-sm leading-6 text-slate-600">
                  Please try again later.
                </p>
              </div>
            )}

            {submissionId ? (
              <div className="mt-6 border-t border-slate-200 pt-5">
                <Link
                  href={registeredCustomerDraftPath(submissionId)}
                  className="rounded-md text-sm font-semibold text-blue-900 outline-none transition-colors hover:text-blue-600 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
                >
                  Return to order setup
                </Link>
              </div>
            ) : null}
          </section>
        </div>
      </main>
    </div>
  )
}
