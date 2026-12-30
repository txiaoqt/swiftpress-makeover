import Link from '@/web/link'
import { CustomerHeader } from '../../../components/layout/customer-notification-header'
import { requireRegisteredCustomerBranch } from '../../../lib/auth/registered-customer-branch'
import { createPublicClient } from '../../../lib/supabase/public'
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
  const catalog = createPublicClient()
    .from('public_service_catalog')
    .select('code, display_name, allows_registered_orders, sort_order')
    .eq('allows_registered_orders', true)
    .order('sort_order', { ascending: true })
    .order('code', { ascending: true })
  const [{ customerId, branch }, { data, error }] = await Promise.all([
    requireRegisteredCustomerBranch(),
    catalog,
  ])

  const servicesAreValid =
    Array.isArray(data) &&
    data.every(isPublicService)

  if (error || !servicesAreValid) {
    return (
      <div className="font-inter">
        <CustomerHeader variant="dashboard" />

        <main className="min-h-screen bg-[#edf1ff] px-4 py-5 sm:px-8 sm:py-10">
          <div className="mx-auto w-full max-w-xl">
            <section className="rounded-lg border border-slate-200 bg-white p-6 text-center shadow-sm sm:p-8">
              <h1 className="text-2xl font-bold tracking-tight text-[#19285f]">
                Services are temporarily unavailable
              </h1>

              <p className="mt-4 text-sm leading-6 text-slate-600">
                SwiftPress could not load the active
                service list. Please try again.
              </p>

              <Link
                href="/dashboard"
                className="mt-6 inline-flex min-h-11 items-center justify-center rounded-lg bg-blue-950 px-5 py-2.5 font-semibold text-white outline-none transition-colors hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
                style={{ color: '#ffffff' }}
              >
                Return to dashboard
              </Link>
            </section>
          </div>
        </main>
      </div>
    )
  }

  const services = data.map((service) => ({
    code: service.code,
    displayName: service.display_name.trim(),
  }))

  return (
    <div className="font-inter">
      <CustomerHeader variant="dashboard" />

      <main className="min-h-screen bg-slate-50 px-4 py-5 sm:px-8 sm:py-10">
        <div className="mx-auto w-full max-w-3xl">
          <section
            aria-labelledby="service-selection-heading"
            className="w-full"
          >
            <Link
              href="/dashboard"
              className="inline-flex min-h-10 items-center gap-1.5 rounded-md px-2 text-sm font-semibold text-slate-700 outline-none transition-colors hover:bg-white/60 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
            >
              <span aria-hidden="true">←</span>
              Return to dashboard
            </Link>

            <h1
              id="service-selection-heading"
              className="mt-2 text-left text-[1.75rem] max-sm:leading-tight sm:mt-4 sm:text-center font-bold tracking-tight text-[#1f306f] sm:text-4xl"
            >
              Choose a Service
            </h1>

            <p className="mt-2 text-left text-base sm:text-center leading-7 text-slate-700 sm:text-lg">
              Select a printing service to get started
            </p>

            {services.length > 0 ? (
              <ServiceSelectionForm
                customerId={customerId}
                branchId={branch.id}
                services={services}
              />
            ) : (
              <div className="mt-6 rounded-lg border border-slate-200 bg-white p-6 text-center shadow-sm">
                <p className="font-semibold text-[#19285f]">
                  No services are currently available
                </p>

                <p className="mt-2 text-sm leading-6 text-slate-600">
                  Please try again later.
                </p>
              </div>
            )}

          </section>
        </div>
      </main>
    </div>
  )
}
