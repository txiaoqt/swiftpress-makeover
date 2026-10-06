import Link from 'next/link'
import { Inter } from 'next/font/google'
import { notFound, redirect } from 'next/navigation'
import { CustomerHeader } from '../../../../components/layout/customer-branding-header'
import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import {
  parseRegisteredCustomerUploadContext,
} from '../../../../lib/order/registered-customer-upload-context'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerDraftBranchSelectionPath,
} from '../../../../lib/order/registered-customer-submission'
import { RegisteredCustomerFileUpload } from './registered-customer-file-upload'
import { ActiveOrderExit } from '../../../../components/order/active-order-exit'
import { parsePhotoConfiguration } from '../../../../lib/order/registered-customer-photo-print'
import { PhotoPrintSetup } from './photo-print-setup'
import { getPublicShopBranding } from '../../../../lib/public/shop-branding'

type DraftUploadPageProps = {
  params: Promise<{
    submissionId: string
  }>
}

type PublicBranch = {
  id: string
  name: string
  address: string
}

type PublicService = {
  code: string
  display_name: string
  allows_registered_orders: boolean
}

const inter = Inter({
  subsets: ['latin'],
  display: 'swap',
})

function isNonBlankText(
  value: unknown,
): value is string {
  return (
    typeof value === 'string' &&
    value.trim().length > 0
  )
}

function isPublicBranch(
  value: unknown,
  expectedBranchId: string,
): value is PublicBranch {
  if (!value || typeof value !== 'object') {
    return false
  }

  const branch = value as Record<string, unknown>

  return (
    branch.id === expectedBranchId &&
    isNonBlankText(branch.name) &&
    isNonBlankText(branch.address)
  )
}

function isPublicService(
  value: unknown,
  expectedServiceCode: string,
): value is PublicService {
  if (!value || typeof value !== 'object') {
    return false
  }

  const service = value as Record<string, unknown>

  return (
    service.code === expectedServiceCode &&
    isNonBlankText(service.display_name) &&
    service.allows_registered_orders === true
  )
}

function UnavailableOrderSetup() {
  return (
    <>
      <CustomerHeader variant="order" showBranchLink={false} />

      <main className="min-h-screen bg-white px-5 py-16 sm:px-8 sm:py-24">
        <section className="mx-auto max-w-xl rounded-2xl border border-slate-200 bg-white p-6 text-center shadow-sm sm:p-8">
          <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
            Order Setup
          </p>
          <h1 className="mt-4 text-2xl font-bold tracking-tight text-[#19285f]">
            This order setup no longer accepts file uploads.
          </h1>
          <p className="mt-4 text-sm leading-6 text-slate-600">
            Return to service selection to start another order setup.
          </p>
          <Link
            href="/order/new"
            className="mt-6 inline-flex min-h-12 items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2"
          >
            Choose a service
          </Link>
        </section>
      </main>
    </>
  )
}

export default async function DraftUploadPage({
  params,
}: DraftUploadPageProps) {
  const { supabase } = await requireRegisteredCustomer()
  const { submissionId: routeSubmissionId } = await params
  const submissionId =
    normalizeRegisteredCustomerSubmissionId(
      routeSubmissionId,
    )

  if (!submissionId) {
    notFound()
  }

  const { data, error } = await supabase.rpc(
    'get_registered_customer_upload_context',
    {
      p_submission_id: submissionId,
    },
  )

  if (error) {
    if (error.code === 'P0002') {
      notFound()
    }

    if (error.code === '42501') {
      redirect('/auth/error')
    }

    if (error.code === '55000') {
      return <UnavailableOrderSetup />
    }

    throw new Error(
      'SwiftPress could not load this order setup.',
    )
  }

  const context =
    parseRegisteredCustomerUploadContext(
      data,
      submissionId,
    )

  if (!context) {
    throw new Error(
      'SwiftPress received invalid upload context.',
    )
  }

  const [branchResult, serviceResult] =
    await Promise.all([
      supabase
        .from('public_active_branches')
        .select('id, name, address')
        .eq('id', context.branch_id)
        .maybeSingle(),
      supabase
        .from('public_service_catalog')
        .select(
          'code, display_name, allows_registered_orders',
        )
        .eq('code', context.service_code)
        .eq('allows_registered_orders', true)
        .maybeSingle(),
    ])

  if (
    branchResult.error ||
    serviceResult.error ||
    !isPublicBranch(
      branchResult.data,
      context.branch_id,
    ) ||
    !isPublicService(
      serviceResult.data,
      context.service_code,
    )
  ) {
    throw new Error(
      'SwiftPress could not verify this order setup.',
    )
  }

  const photoConfiguration = context.service_code === 'photo_print'
    ? await supabase.rpc('get_registered_customer_photo_print_configuration', { p_submission_id: submissionId })
    : null
  const parsedPhotoConfiguration = photoConfiguration && !photoConfiguration.error
    ? parsePhotoConfiguration(photoConfiguration.data)
    : null
  if (context.service_code === 'photo_print' && !parsedPhotoConfiguration) {
    throw new Error('SwiftPress could not load the Photo Print configuration.')
  }
  const branding = parsedPhotoConfiguration ? await getPublicShopBranding() : null

  return (
    <div className={inter.className}>
      <CustomerHeader variant="order" showBranchLink={false} activeSubmissionId={submissionId} />

      <main className="min-h-screen bg-slate-50 px-5 pb-16 pt-6 sm:px-8 sm:pt-8">
        <div className="mx-auto w-full max-w-3xl">
          <nav
            aria-label="Order setup breadcrumb"
            className="flex flex-wrap items-center gap-1.5 text-sm text-slate-600"
          >
            <ActiveOrderExit submissionId={submissionId} kind="main" className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2" />
            <span aria-hidden="true">/</span>
            <ActiveOrderExit
              submissionId={submissionId}
              kind="choose-service"
              className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2"
            />
            <span aria-hidden="true">/</span>
            <span aria-current="page" className="font-semibold text-slate-900">
              Upload
            </span>
          </nav>

          <section
            aria-labelledby="upload-heading"
            className="mt-6"
          >
            <ol
              aria-label="Order setup progress"
              className="mx-auto flex max-w-xs items-center"
            >
              {(context.service_code === 'photo_print'
                ? ['Setup', 'Review', 'Payment']
                : ['Upload', 'Validation', 'Configuration']).map(
                (label, index) => (
                  <li
                    key={label}
                    aria-current={index === 0 ? 'step' : undefined}
                    className="flex flex-1 items-center last:flex-none"
                  >
                    <span className="flex items-center">
                      <span
                        className={`flex size-6 items-center justify-center rounded-full text-xs font-bold ${
                          index === 0
                            ? 'bg-teal-700 text-white'
                            : 'bg-[#c4c9dc] text-white'
                        }`}
                      >
                        {index + 1}
                      </span>
                      <span className="sr-only">{label}</span>
                    </span>
                    {index < 2 ? (
                      <span
                        aria-hidden="true"
                        className="h-px flex-1 bg-[#c4c9dc]"
                      />
                    ) : null}
                  </li>
                ),
              )}
            </ol>

            <div className="mt-4 text-center">
              <p className="text-xs font-semibold uppercase tracking-[0.14em] text-teal-700">
                {serviceResult.data.display_name.trim()}
              </p>
              <h1
                id="upload-heading"
                className="mt-2 text-3xl font-bold tracking-tight text-[#19285f] sm:text-4xl"
              >
                Upload
              </h1>
              <p className="mt-2 text-base leading-6 text-slate-700">
                Upload your files securely
              </p>
            </div>

            <RegisteredCustomerFileUpload
              key={`${context.file_count}:${context.next_storage_object_name ?? 'full'}`}
              context={context}
              cardHeader={(
                <div key="printing-branch" className="flex flex-col gap-3 rounded-lg border border-slate-200 bg-slate-50 px-4 py-3 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <p className="text-xs font-semibold uppercase tracking-[0.14em] text-slate-500">
                    Printing branch
                  </p>
                  <h2 className="mt-1 text-base font-bold text-[#19285f]">
                    {branchResult.data.name.trim()}
                  </h2>
                  <p className="mt-0.5 text-sm leading-5 text-slate-600">
                    {branchResult.data.address.trim()}
                  </p>
                </div>

                <div className="max-w-md">
                  {context.branch_locked ? (
                    <div className="flex items-start gap-3 sm:border-l sm:border-slate-200 sm:pl-5">
                      <span aria-hidden="true" className="flex size-9 shrink-0 items-center justify-center rounded-full bg-blue-100/70 text-[#315fdc]">
                        <svg viewBox="0 0 24 24" fill="none" className="size-4" stroke="currentColor" strokeWidth="1.8">
                          <rect x="5" y="10" width="14" height="10" rx="2" />
                          <path d="M8 10V7a4 4 0 0 1 8 0v3" strokeLinecap="round" />
                        </svg>
                      </span>
                      <div>
                        <p className="text-sm font-semibold text-[#19285f]">
                          Branch locked
                        </p>
                        <p className="mt-1 text-sm leading-6 text-slate-600">
                          Locked after the first file is added.
                        </p>
                      </div>
                    </div>
                  ) : (
                    <Link
                      href={registeredCustomerDraftBranchSelectionPath(
                        submissionId,
                      )}
                      className="inline-flex min-h-10 items-center justify-center rounded-md border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-[#1f306f] outline-none transition-colors hover:border-blue-300 hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
                    >
                      Change Branch
                    </Link>
                  )}
                </div>
              </div>
              )}
              cardFooter={parsedPhotoConfiguration ? (
                <PhotoPrintSetup configuration={parsedPhotoConfiguration} showPricing={branding!.show_pricing} />
              ) : null}
              cancelAction={(
                <ActiveOrderExit
                key="cancel order"
                submissionId={submissionId}
                kind="cancel"
                label="Cancel"
                  className="flex min-h-11 w-full items-center justify-center rounded-lg border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 outline-none transition-colors hover:border-red-300 hover:bg-red-50 hover:text-red-700 active:border-red-400 active:bg-red-100 active:text-red-800 focus-visible:border-red-400 focus-visible:bg-red-50 focus-visible:text-red-700 focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2"
                />
              )}
            />
          </section>
        </div>
      </main>
    </div>
  )
}
