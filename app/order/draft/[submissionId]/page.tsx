import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'
import { CustomerHeader } from '../../../../components/layout/customer-header'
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
      <CustomerHeader showBranchLink={false} />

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

  return (
    <>
      <CustomerHeader showBranchLink={false} activeSubmissionId={submissionId} />

      <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10">
        <div className="mx-auto w-full max-w-5xl">
          <nav
            aria-label="Order setup breadcrumb"
            className="flex flex-wrap items-center gap-2 text-sm text-slate-600"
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
            className="mt-10"
          >
            <ol
              aria-label="Order setup progress"
              className="mx-auto flex max-w-md items-center"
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
                    <span className="flex flex-col items-center gap-2">
                      <span
                        className={`flex size-8 items-center justify-center rounded-full text-sm font-bold ${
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
                        className="mb-6 h-1 flex-1 bg-[#c4c9dc]"
                      />
                    ) : null}
                  </li>
                ),
              )}
            </ol>

            <div className="mt-5 text-center">
              <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
                {serviceResult.data.display_name.trim()}
              </p>
              <h1
                id="upload-heading"
                className="mt-3 text-4xl font-bold tracking-tight text-[#19285f] sm:text-5xl"
              >
                Upload
              </h1>
              <p className="mt-3 text-base leading-7 text-slate-700 sm:text-lg">
                {context.service_code === 'photo_print'
                  ? 'Upload one photo and set Package or Loose Photo Print preferences'
                  : 'Add your file securely to this order setup'}
              </p>
            </div>

            <div className="mt-9 rounded-2xl border border-slate-200 bg-white p-4 shadow-md sm:p-7 lg:p-9">
              <div className="flex flex-col gap-5 rounded-xl bg-[#edf0ff] p-5 sm:flex-row sm:items-start sm:justify-between sm:p-6">
                <div>
                  <p className="text-xs font-semibold uppercase tracking-[0.14em] text-slate-500">
                    Printing branch
                  </p>
                  <h2 className="mt-2 text-xl font-bold text-[#19285f]">
                    {branchResult.data.name.trim()}
                  </h2>
                  <p className="mt-1 text-sm leading-6 text-slate-600">
                    {branchResult.data.address.trim()}
                  </p>
                </div>

                <div className="max-w-md sm:text-right">
                  <p className="text-sm font-semibold text-[#19285f]">
                    {context.branch_locked
                      ? 'Branch locked'
                      : 'Branch can still be changed'}
                  </p>
                  <p className="mt-1 text-sm leading-6 text-slate-600">
                    {context.branch_locked
                      ? 'The branch is locked for this order setup because a file has already been added.'
                      : 'You may change the branch before the first file is added.'}
                  </p>
                  {!context.branch_locked ? (
                    <Link
                      href={registeredCustomerDraftBranchSelectionPath(
                        submissionId,
                      )}
                      className="mt-3 inline-flex rounded-md text-sm font-semibold text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2"
                    >
                      Change order branch
                    </Link>
                  ) : null}
                </div>
              </div>

              <RegisteredCustomerFileUpload
                key={`${context.file_count}:${context.next_storage_object_name ?? 'full'}`}
                context={context}
              />
              {parsedPhotoConfiguration ? <PhotoPrintSetup configuration={parsedPhotoConfiguration} /> : null}
              <ActiveOrderExit submissionId={submissionId} kind="cancel" className="mt-5 inline-flex min-h-11 items-center justify-center rounded-lg border border-red-300 px-4 py-2 text-sm font-semibold text-red-700 hover:bg-red-50" />
            </div>
          </section>
        </div>
      </main>
    </>
  )
}
