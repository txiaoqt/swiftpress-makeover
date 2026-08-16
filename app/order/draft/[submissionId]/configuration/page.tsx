import Link from 'next/link'
import { notFound } from 'next/navigation'
import { CustomerHeader } from '../../../../../components/layout/customer-header'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseRegisteredCustomerBookBindingConfiguration } from '../../../../../lib/order/registered-customer-book-binding-configuration'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerAnalysisPath,
  registeredCustomerDraftPath,
} from '../../../../../lib/order/registered-customer-submission'
import { BookBindingConfigurationForm } from './book-binding-configuration-form'

type ConfigurationPageProps = {
  params: Promise<{ submissionId: string }>
}

export default async function BookBindingConfigurationPage({
  params,
}: ConfigurationPageProps) {
  const { submissionId: routeSubmissionId } = await params
  const submissionId = normalizeRegisteredCustomerSubmissionId(routeSubmissionId)
  if (!submissionId) notFound()

  const { supabase } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc(
    'get_registered_customer_book_binding_configuration',
    { p_submission_id: submissionId },
  )
  const configuration = error
    ? null
    : parseRegisteredCustomerBookBindingConfiguration(data)

  if (!configuration || configuration.submission_id !== submissionId) {
    notFound()
  }

  return (
    <>
      <CustomerHeader showBranchLink={false} />
      <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10">
        <div className="mx-auto w-full max-w-5xl">
          <nav aria-label="Order setup breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-slate-600">
            <Link href="/dashboard" className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]">Main</Link>
            <span aria-hidden="true">/</span>
            <Link href={registeredCustomerDraftPath(submissionId)} className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]">Upload</Link>
            <span aria-hidden="true">/</span>
            <Link href={registeredCustomerAnalysisPath(submissionId)} className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]">Analysis</Link>
            <span aria-hidden="true">/</span>
            <span aria-current="page" className="font-semibold text-slate-900">Configuration</span>
          </nav>

          <Link href={registeredCustomerAnalysisPath(submissionId)} className="mt-8 inline-flex min-h-11 items-center rounded-lg px-2 text-sm font-semibold text-[#315fdc] outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">
            <span aria-hidden="true" className="mr-2">←</span>
            Back to Analysis
          </Link>

          <section className="mt-5 text-center" aria-labelledby="configuration-heading">
            <ol aria-label="Order setup progress" className="mx-auto flex max-w-md items-center">
              <li className="flex flex-1 items-center"><span className="flex size-8 items-center justify-center rounded-full bg-[#243b81] text-sm font-bold text-white">1</span><span className="h-1 flex-1 bg-[#243b81]" /></li>
              <li className="flex flex-1 items-center"><span className="flex size-8 items-center justify-center rounded-full bg-[#243b81] text-sm font-bold text-white">2</span><span className="h-1 flex-1 bg-[#243b81]" /></li>
              <li aria-current="step"><span className="flex size-8 items-center justify-center rounded-full bg-teal-700 text-sm font-bold text-white">3</span></li>
            </ol>
            <h1 id="configuration-heading" className="mt-7 text-4xl font-bold tracking-tight text-[#19285f]">Configuration</h1>
            <p className="mt-3 text-lg text-slate-700">Set your Book Binding preferences</p>
          </section>

          <section aria-labelledby="book-binding-options-heading" className="mt-8 rounded-2xl border border-slate-200 bg-white p-4 shadow-md sm:p-7">
            <div className="rounded-xl border border-[#d8def1] bg-[#edf0ff] p-5 sm:p-7">
              <h2 id="book-binding-options-heading" className="text-2xl font-bold text-[#19285f]">Book Binding Options</h2>
              <div className="mt-6">
                <BookBindingConfigurationForm initialConfiguration={configuration} />
              </div>
            </div>
          </section>
        </div>
      </main>
    </>
  )
}
