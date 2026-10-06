import { TarpaulinConfiguration } from './tarpaulin-configuration'
import Link from 'next/link'
import { notFound } from 'next/navigation'
import { CustomerHeader } from '../../../../../components/layout/customer-branding-header'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseRegisteredCustomerBookBindingConfiguration } from '../../../../../lib/order/registered-customer-book-binding-configuration'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerAnalysisPath,
  registeredCustomerDraftPath,
} from '../../../../../lib/order/registered-customer-submission'
import { BookBindingConfigurationForm } from './book-binding-configuration-form'
import { parseRegisteredCustomerAnalysisResults } from '../../../../../lib/order/registered-customer-analysis-results'
import { parseBwAnalysisResults, parseBwPrintConfiguration } from '../../../../../lib/order/registered-customer-bw-print'
import { BwPrintConfigurationForm } from './bw-print-configuration-form'
import { parseColoredAnalysisResults, parseColoredPrintConfiguration } from '../../../../../lib/order/registered-customer-colored-print'
import { ActiveOrderExit } from '../../../../../components/order/active-order-exit'

type ConfigurationPageProps = {
  params: Promise<{ submissionId: string }>
}

function throwConfigurationLoadError(rpc: string, reason: string, code?: string): never {
  console.error('Registered-Customer configuration load failed', {
    rpc,
    reason,
    code: code ?? null,
  })
  throw new Error('SwiftPress could not load the order configuration')
}

export default async function OrderConfigurationPage({
  params,
}: ConfigurationPageProps) {
  const { submissionId: routeSubmissionId } = await params
  const submissionId = normalizeRegisteredCustomerSubmissionId(routeSubmissionId)
  if (!submissionId) notFound()

  const { supabase } = await requireRegisteredCustomer()
  const service = await supabase.rpc('get_registered_customer_review_service', { p_submission_id: submissionId })
  if (!service.error && service.data === 'tarpaulin_printing') return <TarpaulinConfiguration submissionId={submissionId} />
  const { data: analysisData, error: analysisError } = await supabase.rpc(
    'get_registered_customer_file_analysis_results',
    { p_submission_id: submissionId },
  )
  if (analysisError?.code === 'P0002') notFound()
  if (analysisError) {
    throwConfigurationLoadError(
      'get_registered_customer_file_analysis_results',
      'rpc_error',
      analysisError.code,
    )
  }

  const analysis = parseRegisteredCustomerAnalysisResults(analysisData)
  if (!analysis) {
    throwConfigurationLoadError(
      'get_registered_customer_file_analysis_results',
      'response_contract_rejected',
    )
  }
  if (analysis.submission_id !== submissionId) {
    throwConfigurationLoadError(
      'get_registered_customer_file_analysis_results',
      'submission_mismatch',
    )
  }

  const isBwPrint = analysis.service_code === 'bw_print'
  const isColoredPrint = analysis.service_code === 'colored_print'
  const configurationRpc = isBwPrint
    ? 'get_registered_customer_bw_print_configuration'
    : isColoredPrint
      ? 'get_registered_customer_colored_print_configuration'
      : analysis.service_code === 'book_binding'
        ? 'get_registered_customer_book_binding_configuration'
        : null
  if (!configurationRpc) throwConfigurationLoadError('configuration_dispatch', 'unsupported_service')
  const { data, error } = await supabase.rpc(
    configurationRpc,
    { p_submission_id: submissionId },
  )
  if (error?.code === 'P0002') notFound()
  if (error) throwConfigurationLoadError(configurationRpc, 'rpc_error', error.code)

  const bookConfiguration = analysis.service_code === 'book_binding'
    ? parseRegisteredCustomerBookBindingConfiguration(data)
    : null
  const bwConfiguration = isBwPrint ? parseBwPrintConfiguration(data) : null
  const coloredConfiguration = isColoredPrint ? parseColoredPrintConfiguration(data) : null
  const bwAnalysisResult = isBwPrint
    ? await supabase.rpc('get_registered_customer_bw_print_analysis_results', { p_submission_id: submissionId })
    : null
  const bwAnalysis = bwAnalysisResult && !bwAnalysisResult.error
    ? parseBwAnalysisResults(bwAnalysisResult.data)
    : null
  if (isBwPrint && !bwAnalysis) {
    throwConfigurationLoadError(
      'get_registered_customer_bw_print_analysis_results',
      bwAnalysisResult?.error ? 'rpc_error' : 'response_contract_rejected',
      bwAnalysisResult?.error?.code,
    )
  }
  const coloredAnalysisResult = isColoredPrint
    ? await supabase.rpc('get_registered_customer_colored_print_analysis_results', { p_submission_id: submissionId })
    : null
  const coloredAnalysis = coloredAnalysisResult && !coloredAnalysisResult.error
    ? parseColoredAnalysisResults(coloredAnalysisResult.data)
    : null
  if (isColoredPrint && !coloredAnalysis) {
    throwConfigurationLoadError('get_registered_customer_colored_print_analysis_results', coloredAnalysisResult?.error ? 'rpc_error' : 'response_contract_rejected', coloredAnalysisResult?.error?.code)
  }
  const trustedAnalysis = bwAnalysis ?? coloredAnalysis
  const blankPageKeys = trustedAnalysis?.files.flatMap((file) =>
    file.analysis?.status === 'completed'
      ? file.analysis.pages.filter((page) => page.is_blank).map((page) => `${file.file_id}:${page.page_number}`)
      : [],
  ) ?? []
  const printablePageKeys = trustedAnalysis?.files.flatMap((file) =>
    file.analysis?.status === 'completed'
      ? file.analysis.pages.filter((page) => !page.is_blank).map((page) => `${file.file_id}:${page.page_number}`)
      : [],
  ) ?? []

  const configuration = bookConfiguration ?? bwConfiguration ?? coloredConfiguration
  if (!configuration) {
    throwConfigurationLoadError(configurationRpc, 'response_contract_rejected')
  }
  if (configuration.submission_id !== submissionId) {
    throwConfigurationLoadError(configurationRpc, 'submission_mismatch')
  }

  return (
    <>
      <CustomerHeader variant="order" showBranchLink={false} activeSubmissionId={submissionId} />
      <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10">
        <div className="mx-auto w-full max-w-5xl">
          <nav aria-label="Order setup breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-slate-600">
            <ActiveOrderExit submissionId={submissionId} kind="main" className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]" />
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
            <p className="mt-3 text-lg text-slate-700">Set your {isBwPrint ? 'B&W Print' : isColoredPrint ? 'Colored Print' : 'Book Binding'} preferences</p>
          </section>

          {bwConfiguration ? <BwPrintConfigurationForm initialConfiguration={bwConfiguration} blankPageKeys={blankPageKeys} printablePageKeys={printablePageKeys} /> : null}
          {coloredConfiguration ? <BwPrintConfigurationForm initialConfiguration={coloredConfiguration} blankPageKeys={blankPageKeys} printablePageKeys={printablePageKeys} /> : null}
          {bookConfiguration ? (
            <section aria-labelledby="book-binding-options-heading" className="mt-8 rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
              <h2 id="book-binding-options-heading" className="text-2xl font-bold text-[#19285f]">Book Binding Options</h2>
              <div className="mt-5">
                <BookBindingConfigurationForm initialConfiguration={bookConfiguration} />
              </div>
            </section>
          ) : null}
        </div>
      </main>
    </>
  )
}
