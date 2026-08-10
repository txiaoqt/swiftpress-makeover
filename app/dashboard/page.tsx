import Link from 'next/link'
import { CustomerHeader } from '../../components/layout/customer-header'
import { requireRegisteredCustomerBranch } from '../../lib/auth/registered-customer-branch'

export default async function DashboardPage() {
  const { branch } =
    await requireRegisteredCustomerBranch()

  return (
    <>
      <CustomerHeader />

      <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
        <div className="mx-auto w-full max-w-3xl">
          <section
            aria-labelledby="customer-dashboard-heading"
            className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
          >
            <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
              Registered Customer
            </p>

            <h1
              id="customer-dashboard-heading"
              className="mt-4 text-3xl font-bold tracking-tight text-slate-950"
            >
              Your SwiftPress dashboard
            </h1>

            <p className="mt-3 max-w-2xl text-sm leading-6 text-slate-600">
              Your customer session is active and
              your current ordering branch has been
              verified.
            </p>

            <div className="mt-8 rounded-xl border border-teal-200 bg-teal-50 p-5">
              <p className="text-sm font-semibold text-teal-950">
                Current ordering branch
              </p>

              <p className="mt-2 text-lg font-semibold text-slate-950">
                {branch.name}
              </p>

              <p className="mt-1 text-sm leading-6 text-slate-700">
                {branch.address}
              </p>
            </div>

            <div className="mt-8 rounded-xl border border-slate-200 bg-white p-5">
              <h2 className="text-lg font-semibold text-slate-950">
                Ready to place an order?
              </h2>

              <p className="mt-2 text-sm leading-6 text-slate-600">
                Select an available service and begin
                your order setup.
              </p>

              <Link
                href="/order/new"
                className="mt-4 inline-flex min-h-11 items-center justify-center rounded-lg bg-teal-800 px-4 py-2 text-sm font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"
              >
                Start an Order
              </Link>
            </div>

            <div className="mt-8 rounded-xl border border-slate-200 bg-slate-50 p-5">
              <h2 className="text-lg font-semibold text-slate-950">
                Branch selection is ready
              </h2>

              <p className="mt-2 text-sm leading-6 text-slate-600">
                You may change your selected branch
                before the first file upload. The
                branch used by a submission becomes
                locked when that first upload occurs.
              </p>

              <Link
                href="/branch-selection"
                className="mt-4 inline-flex min-h-11 items-center justify-center rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-800 outline-none transition hover:border-slate-400 hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
              >
                Change branch
              </Link>
            </div>
          </section>
        </div>
      </main>
    </>
  )
}
