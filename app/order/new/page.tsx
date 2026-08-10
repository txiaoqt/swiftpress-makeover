import Link from 'next/link'
import { CustomerHeader } from '../../../components/layout/customer-header'
import { requireRegisteredCustomerBranch } from '../../../lib/auth/registered-customer-branch'
import { ServiceSelectionForm } from './service-selection-form'

type PublicService = {
  code: string
  display_name: string
  allows_registered_orders: boolean
  sort_order: number
}

function isPublicService(
  value: unknown,
): value is PublicService {
  if (
    !value ||
    typeof value !== 'object'
  ) {
    return false
  }

  const service = value as Record<
    string,
    unknown
  >

  return (
    typeof service.code === 'string' &&
    /^[a-z0-9_]+$/.test(service.code) &&
    typeof service.display_name === 'string' &&
    service.display_name.trim().length > 0 &&
    service.allows_registered_orders === true &&
    typeof service.sort_order === 'number' &&
    Number.isInteger(service.sort_order)
  )
}

export default async function NewOrderPage() {
  const { supabase, branch } =
    await requireRegisteredCustomerBranch()

  const { data, error } = await supabase
    .from('public_service_catalog')
    .select(
      'code, display_name, allows_registered_orders, sort_order',
    )
    .eq('allows_registered_orders', true)
    .order('sort_order', {
      ascending: true,
    })
    .order('code', {
      ascending: true,
    })

  const servicesAreValid =
    Array.isArray(data) &&
    data.every(isPublicService)

  if (error || !servicesAreValid) {
    return (
      <>
        <CustomerHeader />

        <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
          <div className="mx-auto w-full max-w-xl">
            <section className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8">
              <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
                Registered Customer
              </p>

              <h1 className="mt-4 text-2xl font-bold tracking-tight text-slate-950">
                Services are temporarily unavailable
              </h1>

              <p className="mt-4 text-sm leading-6 text-slate-600">
                SwiftPress could not load the active
                service list. Please try again.
              </p>

              <Link
                href="/dashboard"
                className="mt-6 inline-flex min-h-12 items-center justify-center rounded-xl bg-teal-800 px-5 py-3 font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"
              >
                Return to dashboard
              </Link>
            </section>
          </div>
        </main>
      </>
    )
  }

  const services = data.map((service) => ({
    code: service.code,
    displayName: service.display_name.trim(),
  }))

  return (
    <>
      <CustomerHeader />

      <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
        <div className="mx-auto w-full max-w-2xl">
          <section
            aria-labelledby="service-selection-heading"
            className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
          >
            <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
              Start an Order
            </p>

            <h1
              id="service-selection-heading"
              className="mt-4 text-3xl font-bold tracking-tight text-slate-950"
            >
              Select a SwiftPress service
            </h1>

            <p className="mt-3 text-sm leading-6 text-slate-600">
              Choose the service for a new order at{' '}
              <span className="font-semibold text-slate-800">
                {branch.name}
              </span>
              . Pricing and file options will be
              confirmed in later steps.
            </p>

            {services.length > 0 ? (
              <ServiceSelectionForm
                services={services}
              />
            ) : (
              <div className="mt-8 rounded-xl border border-slate-200 bg-slate-50 p-5">
                <p className="font-semibold text-slate-950">
                  No services are currently available
                </p>

                <p className="mt-2 text-sm leading-6 text-slate-600">
                  Please try again later.
                </p>
              </div>
            )}

            <div className="mt-8 border-t border-slate-200 pt-6">
              <Link
                href="/dashboard"
                className="rounded-md text-sm font-semibold text-teal-700 hover:text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
              >
                Return to dashboard
              </Link>
            </div>
          </section>
        </div>
      </main>
    </>
  )
}
