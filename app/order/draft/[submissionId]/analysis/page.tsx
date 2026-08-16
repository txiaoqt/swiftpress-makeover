import Link from 'next/link'
import { notFound } from 'next/navigation'
import { CustomerHeader } from '../../../../../components/layout/customer-header'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseRegisteredCustomerAnalysisResults } from '../../../../../lib/order/registered-customer-analysis-results'
import { normalizeRegisteredCustomerSubmissionId, registeredCustomerConfigurationPath, registeredCustomerDraftPath } from '../../../../../lib/order/registered-customer-submission'

type AnalysisPageProps = { params: Promise<{ submissionId: string }> }

const statusText = {
  missing: 'Waiting to begin', queued: 'Queued for analysis', processing: 'Analysis in progress', completed: 'Analysis complete', failed: 'Analysis could not be completed',
} as const

export default async function BookBindingAnalysisPage({ params }: AnalysisPageProps) {
  const { submissionId: routeSubmissionId } = await params
  const submissionId = normalizeRegisteredCustomerSubmissionId(routeSubmissionId)
  if (!submissionId) notFound()
  const { supabase } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc('get_registered_customer_file_analysis_results', { p_submission_id: submissionId })
  const results = error ? null : parseRegisteredCustomerAnalysisResults(data)
  if (!results || results.submission_id !== submissionId || results.service_code !== 'book_binding') notFound()

  const allCompleted = results.files.length > 0 && results.files.every((file) => file.analysis?.status === 'completed')
  const totalPages = allCompleted ? results.files.reduce((total, file) => total + (file.analysis?.total_pages ?? 0), 0) : null

  return <><CustomerHeader showBranchLink={false} /><main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10"><div className="mx-auto w-full max-w-5xl">
    <nav aria-label="Order setup breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-slate-600"><Link href="/dashboard" className="rounded text-[#315fdc] hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]">Main</Link><span aria-hidden="true">/</span><Link href={registeredCustomerDraftPath(submissionId)} className="rounded text-[#315fdc] hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]">Upload</Link><span aria-hidden="true">/</span><span aria-current="page" className="font-semibold text-slate-900">Analysis</span></nav>
    <section className="mt-10 text-center" aria-labelledby="analysis-heading"><ol aria-label="Order setup progress" className="mx-auto flex max-w-md items-center"><li className="flex flex-1 items-center"><span className="flex size-8 items-center justify-center rounded-full bg-[#243b81] text-sm font-bold text-white">1</span><span className="h-1 flex-1 bg-[#243b81]" /></li><li className="flex flex-1 items-center" aria-current="step"><span className="flex size-8 items-center justify-center rounded-full bg-teal-700 text-sm font-bold text-white">2</span><span className="h-1 flex-1 bg-[#c4c9dc]" /></li><li><span className="flex size-8 items-center justify-center rounded-full bg-[#c4c9dc] text-sm font-bold text-white">3</span></li></ol><h1 id="analysis-heading" className="mt-7 text-4xl font-bold tracking-tight text-[#19285f]">Analysis</h1><p className="mt-3 text-lg text-slate-700">Automated document analysis for your Book Binding order</p></section>
    <section className="mt-8 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7"><div className="rounded-xl bg-[#edf0ff] p-5"><div className="grid gap-5 sm:grid-cols-2"><div><p className="text-sm font-medium text-slate-700">Service</p><p className="mt-2 font-bold text-[#19285f]">Book Binding</p></div><div><p className="text-sm font-medium text-slate-700">Total Pages Detected</p><p className="mt-2 font-bold text-[#19285f]">{totalPages === null ? 'Available once all documents are complete' : totalPages}</p></div></div></div>
      <div className="mt-4 rounded-xl bg-[#edf0ff] p-5"><h2 className="text-xl font-bold text-[#19285f]">Uploaded Documents</h2><ol className="mt-4 space-y-3">{results.files.map((file) => { const state = file.analysis?.status ?? 'missing'; return <li key={file.file_id} className="rounded-lg border border-slate-300 bg-white p-4"><p className="font-semibold text-slate-950">{file.original_file_name}</p><p className="mt-2 text-sm text-slate-700">Status: {statusText[state]}</p>{state === 'completed' ? <p className="mt-1 text-sm text-slate-700">Pages detected: {file.analysis?.total_pages}</p> : null}{state === 'failed' ? <p className="mt-1 text-sm text-slate-700">Analysis could not be completed for this document. Please contact SwiftPress for assistance with your order setup.</p> : null}</li> })}</ol></div>
      {allCompleted ? <Link href={registeredCustomerConfigurationPath(submissionId)} className="mt-7 flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Continue to Configuration</Link> : null}
    </section></div></main></>
}
