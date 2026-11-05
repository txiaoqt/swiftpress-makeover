import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'
import { CustomerHeader } from '../../../../../components/layout/customer-branding-header'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseRegisteredCustomerAnalysisResults } from '../../../../../lib/order/registered-customer-analysis-results'
import { registeredCustomerAnalysisObservationState } from '../../../../../lib/order/registered-customer-analysis-observation'
import { normalizeRegisteredCustomerSubmissionId, registeredCustomerConfigurationPath, registeredCustomerDraftPath } from '../../../../../lib/order/registered-customer-submission'
import { parseBwAnalysisResults } from '../../../../../lib/order/registered-customer-bw-print'
import { bwPageBaseAnalysisLabel, bwPageVisualAnalysisLabel, bwPageLogoAnalysisLabel } from './bw-page-base-analysis-label'
import { CanonicalPdfPreview } from '../../../../../components/order/canonical-pdf-preview'
import { isDocxFileName } from '../../../../../lib/order/canonical-artifact'
import { coloredPageContentLabel, parseColoredAnalysisResults } from '../../../../../lib/order/registered-customer-colored-print'
import { ActiveOrderExit } from '../../../../../components/order/active-order-exit'
import { logRegisteredOrderRpcDiagnostic } from '../../../../../lib/order/registered-order-rpc-diagnostic'

type AnalysisPageProps = { params: Promise<{ submissionId: string }> }

const statusText = {
  missing: 'Waiting to begin', queued: 'Queued for analysis', processing: 'Analysis in progress', completed: 'Analysis complete', failed: 'Analysis could not be completed',
} as const

export default async function AnalysisPage({ params }: AnalysisPageProps) {
  const { submissionId: routeSubmissionId } = await params
  const submissionId = normalizeRegisteredCustomerSubmissionId(routeSubmissionId)
  if (!submissionId) notFound()
  const { supabase } = await requireRegisteredCustomer()
  const service = await supabase.rpc('get_registered_customer_review_service', { p_submission_id: submissionId })
  if (service.error) {
    logRegisteredOrderRpcDiagnostic({ rpc: 'get_registered_customer_review_service', stage: 'rpc_error', error: { code: service.error.code }, data: null })
    if (['P0002', '42501'].includes(service.error.code)) notFound()
    throw new Error('SwiftPress could not load the order service. Please try again.')
  }
  if (!service.error && service.data === 'tarpaulin_printing') redirect(registeredCustomerConfigurationPath(submissionId))
  const { data, error } = await supabase.rpc('get_registered_customer_file_analysis_results', { p_submission_id: submissionId })
  if (error) {
    // These existing read-contract codes conceal missing, inaccessible and
    // no-longer-editable drafts equally. Dependency failures are never absence.
    logRegisteredOrderRpcDiagnostic({ rpc: 'get_registered_customer_file_analysis_results', stage: 'rpc_error', error: { code: error.code }, data: null })
    if (['P0002', '42501'].includes(error.code)) notFound()
    throw new Error('SwiftPress could not load the analysis. Please try again.')
  }
  const results = parseRegisteredCustomerAnalysisResults(data)
  if (!results || results.submission_id !== submissionId) {
    logRegisteredOrderRpcDiagnostic({ rpc: 'get_registered_customer_file_analysis_results', stage: 'parser_rejection', error: null, data })
    throw new Error('SwiftPress rejected an invalid analysis response')
  }

  const isBwPrint = results.service_code === 'bw_print'
  const isColoredPrint = results.service_code === 'colored_print'
  if (results.service_code !== 'book_binding' && !isBwPrint && !isColoredPrint) notFound()
  const observationState = registeredCustomerAnalysisObservationState(results)
  if (observationState === 'idle' || observationState === 'queued' || observationState === 'processing') {
    redirect(registeredCustomerDraftPath(submissionId))
  }
  const bwResult = isBwPrint
    ? await supabase.rpc('get_registered_customer_bw_print_analysis_results', { p_submission_id: submissionId })
    : null
  if (bwResult?.error) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'get_registered_customer_bw_print_analysis_results',
      stage: 'rpc_error',
      error: { code: bwResult.error.code },
      data: null,
      serviceCode: 'bw_print',
    })
    throw new Error('SwiftPress could not load the B&W Print analysis')
  }
  const bwAnalysis = bwResult && !bwResult.error ? parseBwAnalysisResults(bwResult.data) : null
  if (isBwPrint && !bwAnalysis) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'get_registered_customer_bw_print_analysis_results',
      stage: 'parser_rejection',
      error: null,
      data: bwResult?.data,
      serviceCode: 'bw_print',
    })
    throw new Error('SwiftPress rejected an invalid B&W Print analysis response')
  }
  const coloredResult = isColoredPrint
    ? await supabase.rpc('get_registered_customer_colored_print_analysis_results', { p_submission_id: submissionId })
    : null
  if (coloredResult?.error) {
    logRegisteredOrderRpcDiagnostic({ rpc: 'get_registered_customer_colored_print_analysis_results', stage: 'rpc_error', error: { code: coloredResult.error.code }, data: null, serviceCode: 'colored_print' })
    throw new Error('SwiftPress could not load the Colored Print analysis')
  }
  const coloredAnalysis = coloredResult && !coloredResult.error ? parseColoredAnalysisResults(coloredResult.data) : null
  if (isColoredPrint && !coloredAnalysis) {
    logRegisteredOrderRpcDiagnostic({ rpc: 'get_registered_customer_colored_print_analysis_results', stage: 'parser_rejection', error: null, data: coloredResult?.data, serviceCode: 'colored_print' })
    throw new Error('SwiftPress rejected an invalid Colored Print analysis response')
  }

  const allCompleted = results.files.length > 0 && results.files.every((file) => file.analysis?.status === 'completed')
  const totalPages = allCompleted ? results.files.reduce((total, file) => total + (file.analysis?.total_pages ?? 0), 0) : null
  const bwPages = bwAnalysis?.files.flatMap((file) => file.analysis?.pages ?? []) ?? []
  const coloredPages = coloredAnalysis?.files.flatMap((file) => file.analysis?.pages ?? []) ?? []
  const documentPages = isColoredPrint ? coloredPages : bwPages
  const printablePages = (isBwPrint || isColoredPrint) && allCompleted ? documentPages.filter((page) => !page.is_blank).length : null
  const blankPages = (isBwPrint || isColoredPrint) && allCompleted ? documentPages.filter((page) => page.is_blank).length : null
  const hasPrintableContent = printablePages === null || printablePages > 0

  return <><CustomerHeader variant="order" showBranchLink={false} activeSubmissionId={submissionId} /><main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10"><div className="mx-auto w-full max-w-5xl">
    <nav aria-label="Order setup breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-slate-600"><ActiveOrderExit submissionId={submissionId} kind="main" className="rounded text-[#315fdc] hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]" /><span aria-hidden="true">/</span><Link href={registeredCustomerDraftPath(submissionId)} className="rounded text-[#315fdc] hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]">Upload</Link><span aria-hidden="true">/</span><span aria-current="page" className="font-semibold text-slate-900">Analysis</span></nav>
    <section className="mt-10 text-center" aria-labelledby="analysis-heading"><ol aria-label="Order setup progress" className="mx-auto flex max-w-md items-center"><li className="flex flex-1 items-center"><span className="flex size-8 items-center justify-center rounded-full bg-[#243b81] text-sm font-bold text-white">1</span><span className="h-1 flex-1 bg-[#243b81]" /></li><li className="flex flex-1 items-center" aria-current="step"><span className="flex size-8 items-center justify-center rounded-full bg-teal-700 text-sm font-bold text-white">2</span><span className="h-1 flex-1 bg-[#c4c9dc]" /></li><li><span className="flex size-8 items-center justify-center rounded-full bg-[#c4c9dc] text-sm font-bold text-white">3</span></li></ol><h1 id="analysis-heading" className="mt-7 text-4xl font-bold tracking-tight text-[#19285f]">Analysis</h1><p className="mt-3 text-lg text-slate-700">Automated document analysis for your {isBwPrint ? 'B&W Print' : isColoredPrint ? 'Colored Print' : 'Book Binding'} order</p></section>
    <section className="mt-8 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7"><div className="rounded-xl bg-[#edf0ff] p-5"><div className={`grid gap-5 ${isBwPrint || isColoredPrint ? 'sm:grid-cols-3' : 'sm:grid-cols-2'}`}><div><p className="text-sm font-medium text-slate-700">Service</p><p className="mt-2 font-bold text-[#19285f]">{isBwPrint ? 'B&W Print' : isColoredPrint ? 'Colored Print' : 'Book Binding'}</p></div><div><p className="text-sm font-medium text-slate-700">Source Pages Detected</p><p className="mt-2 font-bold text-[#19285f]">{totalPages === null ? 'Available once all documents are complete' : totalPages}</p></div>{isBwPrint || isColoredPrint ? <div><p className="text-sm font-medium text-slate-700">Printable Pages</p><p className="mt-2 font-bold text-[#19285f]">{printablePages === null ? 'Available once analysis is complete' : printablePages}{blankPages ? ` (${blankPages} blank skipped)` : ''}</p></div> : null}</div></div>
      <div className="mt-4 rounded-xl bg-[#edf0ff] p-5"><h2 className="text-xl font-bold text-[#19285f]">Uploaded Documents</h2><ol className="mt-4 space-y-3">{results.files.map((file) => { const state = file.analysis?.status ?? 'missing'; return <li key={file.file_id} className="flex flex-col gap-3 rounded-lg border border-slate-300 bg-white p-4 sm:flex-row sm:items-start"><span aria-hidden="true" className="grid size-10 shrink-0 place-items-center rounded-lg bg-blue-50 text-[#315fdc]"><svg viewBox="0 0 24 24" fill="none" className="size-5" stroke="currentColor" strokeWidth="1.8"><path d="M6 3.5h8l4 4v13H6v-17Z" strokeLinejoin="round"/><path d="M14 3.5v4h4M9 12h6M9 15.5h6" strokeLinecap="round" strokeLinejoin="round"/></svg></span><div className="min-w-0 flex-1"><div className="flex flex-col gap-2 sm:flex-row sm:items-start sm:justify-between"><p className="break-words font-semibold text-slate-950">{file.original_file_name}</p><span className={`w-fit shrink-0 rounded-full px-3 py-1 text-xs font-semibold ${state === 'completed' ? 'bg-emerald-100 text-emerald-900' : state === 'failed' ? 'bg-red-100 text-red-900' : 'bg-amber-100 text-amber-950'}`}>{statusText[state]}</span></div>{state === 'completed' ? <p className="mt-1 text-sm text-slate-600">{file.analysis?.total_pages} {file.analysis?.total_pages === 1 ? 'page' : 'pages'} detected</p> : null}{state === 'failed' ? <p className="mt-2 text-sm text-slate-700">Analysis could not be completed for this document. Please contact SwiftPress for assistance with your order setup.</p> : null}</div></li> })}</ol></div>
      {results.files.map((file) => file.analysis?.status === 'completed' ? <CanonicalPdfPreview key={file.file_id} fileId={file.file_id} fileName={file.original_file_name} isDocx={isDocxFileName(file.original_file_name)} showDisplayFileName={false} customerHelperText="Review the final document that will be used for printing." /> : null)}
      {bwAnalysis && allCompleted ? <div className="mt-4 rounded-xl bg-[#edf0ff] p-4 sm:p-5"><h2 className="text-xl font-bold text-[#19285f]">Per-page Analysis</h2><div className="mt-4 overflow-x-auto rounded-lg border border-slate-200 bg-white"><table className="w-full min-w-[760px] text-left text-sm"><thead className="bg-[#c7d4ff] text-xs uppercase text-[#19285f]"><tr><th className="px-4 py-3">File / Page</th><th className="px-4 py-3">Base Page Content Coverage</th><th className="px-4 py-3">Visual Content Coverage</th><th className="px-4 py-3">Logo</th></tr></thead><tbody className="divide-y">{bwAnalysis.files.flatMap((file) => file.analysis?.pages.map((page) => <tr key={`${file.file_id}-${page.page_number}`}><td className="max-w-60 px-4 py-3"><span className="block truncate font-medium">{file.original_file_name}</span><span className="text-slate-500">Page {page.page_number}</span></td><td className="px-4 py-3">{bwPageBaseAnalysisLabel(page)}</td><td className="px-4 py-3">{bwPageVisualAnalysisLabel(page)}</td><td className="px-4 py-3">{bwPageLogoAnalysisLabel(page)}</td></tr>) ?? [])}</tbody></table></div></div> : null}
      {coloredAnalysis && allCompleted ? <div className="mt-4 rounded-xl bg-[#edf0ff] p-4 sm:p-5"><h2 className="text-xl font-bold text-[#19285f]">Per-page Analysis</h2><p className="mt-2 text-sm text-slate-600">Shows detected Colored content coverage and the applicable pricing for each page.</p><div className="mt-4 overflow-x-auto rounded-lg border border-slate-200 bg-white"><table className="w-full min-w-[680px] text-left text-sm"><thead className="bg-[#c7d4ff] text-xs uppercase text-[#19285f]"><tr><th className="px-4 py-3">File / Page</th><th className="px-4 py-3">Page Content / Coverage</th><th className="px-4 py-3">Pricing</th></tr></thead><tbody className="divide-y">{coloredAnalysis.files.flatMap((file) => file.analysis?.pages.map((page) => <tr key={`${file.file_id}-${page.page_number}`}><td className="max-w-60 px-4 py-3"><span className="block truncate font-medium">{file.original_file_name}</span><span className="text-slate-500">Page {page.page_number}</span></td><td className="px-4 py-3 font-semibold text-[#19285f]">{coloredPageContentLabel(page)}</td><td className="px-4 py-3">{page.is_blank ? 'No production charge' : page.commercial_pricing_mode === 'bw_text' ? 'B&W Base Pricing' : page.commercial_pricing_mode === 'colored_visual' ? 'Colored Pricing' : page.page_classification === 'MONOCHROME' ? 'Applicable B&W rate and verified surcharges' : 'Colored'}</td></tr>) ?? [])}</tbody></table></div></div> : null}
      {allCompleted && !hasPrintableContent ? <p role="alert" className="mt-7 rounded-xl border border-amber-300 bg-amber-50 p-4 text-center font-semibold text-amber-950">No printable content was detected in the uploaded document. Replace or remove the file to continue.</p> : null}
    </section>
      <div className="mx-auto mt-4 flex w-full max-w-xl flex-col gap-3">
        {allCompleted && hasPrintableContent ? <Link href={registeredCustomerConfigurationPath(submissionId)} className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold !text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Continue to Configuration</Link> : null}
        <ActiveOrderExit submissionId={submissionId} kind="cancel" label="Cancel" className="flex min-h-11 w-full items-center justify-center rounded-lg border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 outline-none transition-colors hover:border-red-300 hover:bg-red-50 hover:text-red-700 active:border-red-400 active:bg-red-100 active:text-red-800 focus-visible:border-red-400 focus-visible:bg-red-50 focus-visible:text-red-700 focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2" />
      </div>
    </div></main></>
}
