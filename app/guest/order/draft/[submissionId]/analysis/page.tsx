import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'
import { readGuestCredentials } from '../../../../../../lib/auth/guest-session'
import { parseRegisteredCustomerAnalysisResults } from '../../../../../../lib/order/registered-customer-analysis-results'
import { parseBwAnalysisResults } from '../../../../../../lib/order/registered-customer-bw-print'
import { coloredPageContentLabel, parseColoredAnalysisResults } from '../../../../../../lib/order/registered-customer-colored-print'
import { bwPageBaseAnalysisLabel } from '../../../../../order/draft/[submissionId]/analysis/bw-page-base-analysis-label'
import { createAdminClient } from '../../../../../../lib/supabase/admin'
import { logGuestRpcDiagnostic } from '../../../../../../lib/guest/guest-rpc-diagnostic'
import { guestServiceLabel } from '../../../../../../lib/guest/presentation'
import { guestAnalysisObservationState } from '../../../../../../lib/guest/guest-analysis-observation'
import { GuestCanonicalPreview } from '../../../../canonical-preview'
import { GuestWorkflowProgress } from '../../../../workflow-progress'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const labels = { queued: 'Queued for analysis', processing: 'Analysis in progress', completed: 'Analysis complete', failed: 'Analysis could not be completed' } as const

export default async function GuestAnalysisPage({ params }: { params: Promise<{ submissionId: string }> }) {
  const { submissionId } = await params
  if (!uuidPattern.test(submissionId)) notFound()
  const credentials = await readGuestCredentials()
  if (!credentials) redirect('/guest/session-ended')
  const admin = createAdminClient()
  const args = { p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: submissionId }
  const { data, error } = await admin.rpc('get_guest_file_analysis_results', args)
  if (error) logGuestRpcDiagnostic({ rpc: 'get_guest_file_analysis_results', stage: 'rpc_error', error, data })
  if (error?.code === '28000') redirect('/guest/session-ended')
  if (error || !data) notFound()
  const results = parseRegisteredCustomerAnalysisResults(data)
  if (!results) {
    logGuestRpcDiagnostic({ rpc: 'get_guest_file_analysis_results', stage: 'parser_rejection', error: null, data })
    notFound()
  }
  if (results.submission_id !== submissionId) {
    logGuestRpcDiagnostic({ rpc: 'get_guest_file_analysis_results', stage: 'identity_mismatch', error: null, data })
    notFound()
  }
  const isBwPrint = results.service_code === 'bw_print'
  const isColoredPrint = results.service_code === 'colored_print'
  const isBookBinding = results.service_code === 'book_binding'
  if (!isBwPrint && !isColoredPrint && !isBookBinding) {
    logGuestRpcDiagnostic({ rpc: 'get_guest_file_analysis_results', stage: 'service_mismatch', error: null, data })
    notFound()
  }
  if (guestAnalysisObservationState(results) !== 'completed') redirect(`/guest/order/draft/${submissionId}`)
  const complete = true
  let bw: ReturnType<typeof parseBwAnalysisResults> = null
  let colored: ReturnType<typeof parseColoredAnalysisResults> = null
  if (complete && isBwPrint) {
    const response = await admin.rpc('get_guest_bw_print_analysis_results', args)
    if (response.error) logGuestRpcDiagnostic({ rpc: 'get_guest_bw_print_analysis_results', stage: 'rpc_error', error: response.error, data: response.data, serviceCode: 'bw_print' })
    if (response.error?.code === '28000') redirect('/guest/session-ended')
    if (response.error) throw new Error('SwiftPress could not load the B&W Print analysis')
    bw = parseBwAnalysisResults(response.data)
    const stage = !bw ? 'parser_rejection' : bw.submission_id !== submissionId ? 'identity_mismatch' : bw.service_code !== 'bw_print' ? 'service_mismatch' : null
    if (stage) {
      if (response.data != null) logGuestRpcDiagnostic({ rpc: 'get_guest_bw_print_analysis_results', stage, error: null, data: response.data, serviceCode: 'bw_print' })
      throw new Error('SwiftPress rejected an invalid B&W Print analysis response')
    }
  } else if (complete && isColoredPrint) {
    const response = await admin.rpc('get_guest_colored_print_analysis_results', args)
    if (response.error) logGuestRpcDiagnostic({ rpc: 'get_guest_colored_print_analysis_results', stage: 'rpc_error', error: response.error, data: response.data, serviceCode: 'colored_print' })
    if (response.error?.code === '28000') redirect('/guest/session-ended')
    if (response.error) throw new Error('SwiftPress could not load the Colored Print analysis')
    colored = parseColoredAnalysisResults(response.data)
    const stage = !colored ? 'parser_rejection' : colored.submission_id !== submissionId ? 'identity_mismatch' : colored.service_code !== 'colored_print' ? 'service_mismatch' : null
    if (stage) {
      if (response.data != null) logGuestRpcDiagnostic({ rpc: 'get_guest_colored_print_analysis_results', stage, error: null, data: response.data, serviceCode: 'colored_print' })
      throw new Error('SwiftPress rejected an invalid Colored Print analysis response')
    }
  }
  const pages = bw?.files.flatMap(file => file.analysis?.pages ?? []) ?? colored?.files.flatMap(file => file.analysis?.pages ?? []) ?? []
  const printable = pages.filter(page => !page.is_blank).length
  const hasPrintableContent = isBookBinding || printable > 0
  const previewFiles = results.files.filter(file => file.analysis?.status === 'completed').map(file => ({ id: file.file_id, original_file_name: file.original_file_name, validation_status: 'valid' }))

  return <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10"><div className="mx-auto w-full max-w-5xl">
    <GuestWorkflowProgress submissionId={submissionId} step="Analysis" />
    <header className="mt-10 text-center"><p className="text-sm font-bold uppercase tracking-[0.14em] text-teal-700">{guestServiceLabel(results.service_code)}</p><h1 className="mt-2 text-4xl font-bold tracking-tight text-[#19285f]">Analysis</h1><p className="mt-3 text-lg text-slate-700">Automated document analysis for your {guestServiceLabel(results.service_code)} order</p></header>
    <section className="mt-8 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7">
      <div className={`grid gap-5 rounded-xl bg-[#edf0ff] p-5 ${isBookBinding ? 'sm:grid-cols-2' : 'sm:grid-cols-3'}`}>
        <div><p className="text-sm font-medium text-slate-700">Service</p><p className="mt-2 font-bold text-[#19285f]">{guestServiceLabel(results.service_code)}</p></div>
        <div><p className="text-sm font-medium text-slate-700">Source Pages Detected</p><p className="mt-2 font-bold text-[#19285f]">{complete ? results.files.reduce((sum, file) => sum + (file.analysis?.total_pages ?? 0), 0) : 'Available once all documents are complete'}</p></div>
        {!isBookBinding ? <div><p className="text-sm font-medium text-slate-700">Printable Pages</p><p className="mt-2 font-bold text-[#19285f]">{complete ? printable : 'Available once analysis is complete'}{complete && pages.length > printable ? ` (${pages.length - printable} blank skipped)` : ''}</p></div> : null}
      </div>
      <div className="mt-4 rounded-xl bg-[#edf0ff] p-5">
  <h2 className="text-xl font-bold text-[#19285f]">
    Uploaded Documents
  </h2>

  <ol className="mt-4 space-y-3">
    {results.files.map((file) => (
      <li
        key={file.file_id}
        className="flex flex-col gap-3 rounded-lg border border-slate-300 bg-white px-4 py-3 sm:flex-row sm:items-center sm:justify-between"
      >
        <div className="min-w-0">
          <p className="break-words font-semibold text-slate-950">
            {file.original_file_name}
          </p>
          {file.analysis?.total_pages ? (
            <p className="mt-1 text-sm text-slate-500">
              {file.analysis.total_pages} {file.analysis.total_pages === 1 ? 'page' : 'pages'}
            </p>
          ) : null}
        </div>

        {file.analysis ? (
          <span className={`w-fit shrink-0 rounded-full px-3 py-1 text-xs font-semibold ${file.analysis.status === 'completed' ? 'bg-emerald-50 text-emerald-700' : 'bg-amber-50 text-amber-800'}`}>
            {labels[file.analysis.status]}
          </span>
        ) : (
          <span className="w-fit shrink-0 rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-600">
            Waiting to begin
          </span>
        )}
      </li>
    ))}
  </ol>
</div>
      <GuestCanonicalPreview files={previewFiles} />
      {bw ? <div className="mt-4 rounded-xl bg-[#edf0ff] p-4 sm:p-5"><h2 className="text-xl font-bold text-[#19285f]">Per-page Analysis</h2><p className="mt-2 text-sm text-slate-600">Analysis results are used with the shop&apos;s active rates to calculate your print cost.</p><div className="mt-4 overflow-x-auto rounded-lg border border-slate-200 bg-white"><table className="w-full min-w-[760px] text-left text-sm"><thead className="bg-[#c7d4ff] text-xs uppercase text-[#19285f]"><tr><th className="px-4 py-3">File / Page</th><th className="px-4 py-3">Page Content</th><th className="px-4 py-3">Visual Content</th><th className="px-4 py-3">Logo</th></tr></thead><tbody className="divide-y">{bw.files.flatMap(file => file.analysis?.pages.map(page => <tr key={file.file_id + ':' + page.page_number}><td className="max-w-60 px-4 py-3"><span className="block truncate font-medium">{file.original_file_name}</span><span className="text-slate-500">Page {page.page_number}</span></td><td className="px-4 py-3">{bwPageBaseAnalysisLabel(page)}</td><td className="px-4 py-3">{page.visual_content_state === 'DETECTED' ? `Visual surcharge applies (${page.visual_content_union_pct.toFixed(2)}%)` : 'No visual surcharge'}</td><td className="px-4 py-3">{page.logo_state === 'DETECTED' ? page.visual_only ? 'Logo included in base price' : 'Logo surcharge applies' : 'No logo surcharge'}</td></tr>) ?? [])}</tbody></table></div></div> : null}
      {colored ? <div className="mt-4 rounded-xl bg-[#edf0ff] p-4 sm:p-5"><h2 className="text-xl font-bold text-[#19285f]">Per-page Analysis</h2><p className="mt-2 text-sm text-slate-600">Shows how much color was detected on each page for pricing.</p><div className="mt-4 overflow-x-auto rounded-lg border border-slate-200 bg-white"><table className="w-full min-w-[680px] text-left text-sm"><thead className="bg-[#c7d4ff] text-xs uppercase text-[#19285f]"><tr><th className="px-4 py-3">File / Page</th><th className="px-4 py-3">Color on Page</th><th className="px-4 py-3">Pricing</th></tr></thead><tbody className="divide-y">{colored.files.flatMap(file => file.analysis?.pages.map(page => <tr key={file.file_id + ':' + page.page_number}><td className="max-w-60 px-4 py-3"><span className="block truncate font-medium">{file.original_file_name}</span><span className="text-slate-500">Page {page.page_number}</span></td><td className="px-4 py-3 font-semibold text-[#19285f]">{coloredPageContentLabel(page)}</td><td className="px-4 py-3">{page.is_blank ? 'No production charge' : page.page_classification === 'MONOCHROME' ? 'Applicable B&W rate and verified surcharges' : 'Colored base tier only'}</td></tr>) ?? [])}</tbody></table></div></div> : null}
      {complete && !hasPrintableContent ? <p role="alert" className="mt-7 rounded-xl border border-amber-300 bg-amber-50 p-4 text-center font-semibold text-amber-950">No printable content was detected. Replace the file to continue.</p> : null}
    </section>
    <div className="mx-auto mt-6 flex w-full flex-col items-center gap-3 sm:w-[70%]">
      {complete && hasPrintableContent ? (
        <Link
          href={`/guest/order/draft/${submissionId}/configuration`}
          className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2"
        >
          Continue to Configuration
        </Link>
      ) : null}

      <Link
        href={`/guest/order/draft/${submissionId}`}
        className="flex min-h-12 w-full items-center justify-center rounded-xl border border-slate-300 bg-white px-5 py-3 text-sm font-semibold text-slate-700 outline-none transition-colors hover:border-red-300 hover:bg-red-50 hover:text-red-700 active:border-red-400 active:bg-red-100 active:text-red-800 focus-visible:border-red-400 focus-visible:bg-red-50 focus-visible:text-red-700 focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2"
      >
        Back to files
      </Link>
    </div>
  </div></main>
}
