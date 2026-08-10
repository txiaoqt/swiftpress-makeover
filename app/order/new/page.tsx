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
  const { supabase } =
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

        <main className="min-h-screen bg-white px-5 py-16 sm:px-8 sm:py-24">
          <div className="mx-auto w-full max-w-xl">
            <section className="rounded-2xl border border-slate-200 bg-white p-6 text-center shadow-sm sm:p-8">
              <h1 className="text-2xl font-bold tracking-tight text-[#19285f]">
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

      <main className="min-h-screen bg-white px-5 py-14 sm:px-8 sm:py-20 lg:py-24">
        <div className="mx-auto w-full max-w-[42rem]">
          <section
            aria-labelledby="service-selection-heading"
            className="w-full"
          >
            <h1
              id="service-selection-heading"
              className="text-center text-4xl font-bold tracking-tight text-[#19285f] sm:text-5xl"
            >
              Choose a Service
            </h1>

            <p className="mt-4 text-center text-base leading-7 text-slate-700 sm:text-lg">
              Select a printing service to get started
            </p>

            {services.length > 0 ? (
              <ServiceSelectionForm
                services={services}
              />
            ) : (
              <div className="mt-10 rounded-2xl border border-slate-200 bg-slate-50 p-6 text-center">
                <p className="font-semibold text-[#19285f]">
                  No services are currently available
                </p>

                <p className="mt-2 text-sm leading-6 text-slate-600">
                  Please try again later.
                </p>
              </div>
            )}

            <div className="mt-10 text-center">
              <Link
                href="/dashboard"
                className="inline-flex rounded-md text-sm font-semibold text-teal-700 hover:text-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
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
