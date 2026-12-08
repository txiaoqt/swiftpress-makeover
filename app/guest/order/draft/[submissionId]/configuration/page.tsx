import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'
import { readGuestCredentials } from '../../../../../../lib/auth/guest-session'
import { parseRegisteredCustomerBookBindingConfiguration } from '../../../../../../lib/order/registered-customer-book-binding-configuration'
import { parseBwAnalysisResults, parseBwPrintConfiguration } from '../../../../../../lib/order/registered-customer-bw-print'
import { parseColoredAnalysisResults, parseColoredPrintConfiguration } from '../../../../../../lib/order/registered-customer-colored-print'
import { parsePhotoConfiguration } from '../../../../../../lib/order/registered-customer-photo-print'
import { createAdminClient } from '../../../../../../lib/supabase/admin'
import { logGuestRpcDiagnostic } from '../../../../../../lib/guest/guest-rpc-diagnostic'
import { GuestWorkflowProgress } from '../../../../workflow-progress'
import { GuestBookBindingForm } from './book-binding-form'
import { GuestBwPrintForm } from './bw-print-form'
import { GuestColoredPrintForm } from './colored-print-form'
import { GuestPhotoPrintForm } from './photo-print-form'
import { getPublicShopBranding } from '../../../../../../lib/public/shop-branding'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export default async function GuestConfigurationPage({ params }: { params: Promise<{ submissionId: string }> }) {
  const { submissionId } = await params
  if (!uuid.test(submissionId)) notFound()
  const credentials = await readGuestCredentials()
  if (!credentials) redirect('/guest/session-ended')
  const admin = createAdminClient()
  const args = { p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: submissionId }
  const submission = await admin.rpc('get_guest_submission', args)
  if (submission.error) logGuestRpcDiagnostic({ rpc: 'get_guest_submission', stage: 'rpc_error', error: submission.error, data: submission.data })
  if (submission.error?.code === '28000') redirect('/guest/session-ended')
  if (submission.error?.code === 'P0002') notFound()
  if (submission.error) throw new Error('SwiftPress could not load the Guest draft. Please retry.')
  if (!submission.data || typeof submission.data !== 'object' || Array.isArray(submission.data)) throw new Error('SwiftPress received an invalid Guest draft response.')
  const service = (submission.data as Record<string, unknown>).service_code
  if (['bw_print','colored_print','book_binding'].includes(String(service))) redirect(`/guest/order/draft/${submissionId}`)
  if (!['book_binding', 'bw_print', 'colored_print', 'photo_print'].includes(String(service))) notFound()
  const rpc = service === 'bw_print' ? 'get_guest_bw_print_configuration' : service === 'colored_print' ? 'get_guest_colored_print_configuration' : service === 'photo_print' ? 'get_guest_photo_print_configuration' : 'get_guest_book_binding_configuration'
  const response = await admin.rpc(rpc, args)
  if (response.error) logGuestRpcDiagnostic({ rpc, stage: 'rpc_error', error: response.error, data: response.data, serviceCode: service as 'book_binding' | 'bw_print' | 'colored_print' | 'photo_print' })
  if (response.error?.code === '28000') redirect('/guest/session-ended')
  if (response.error?.code === 'P0002') notFound()
  if (response.error) throw new Error('SwiftPress could not load the Guest configuration')
  const book = service === 'book_binding' ? parseRegisteredCustomerBookBindingConfiguration(response.data) : null
  const bw = service === 'bw_print' ? parseBwPrintConfiguration(response.data) : null
  const colored = service === 'colored_print' ? parseColoredPrintConfiguration(response.data) : null
  const photo = service === 'photo_print' ? parsePhotoConfiguration(response.data) : null
  const branding = photo ? await getPublicShopBranding() : null
  const parsed = book ?? bw ?? colored ?? photo
  if (!parsed && response.data != null) logGuestRpcDiagnostic({ rpc, stage: 'parser_rejection', error: null, data: response.data, serviceCode: service as 'book_binding' | 'bw_print' | 'colored_print' | 'photo_print' })
  if (parsed && parsed.service_code !== service) logGuestRpcDiagnostic({ rpc, stage: 'service_mismatch', error: null, data: response.data, serviceCode: service as 'book_binding' | 'bw_print' | 'colored_print' | 'photo_print' })
  if (parsed && parsed.submission_id !== submissionId) logGuestRpcDiagnostic({ rpc, stage: 'identity_mismatch', error: null, data: response.data, serviceCode: service as 'book_binding' | 'bw_print' | 'colored_print' | 'photo_print' })
  if (!parsed || parsed.service_code !== service || parsed.submission_id !== submissionId) throw new Error('SwiftPress could not load the Guest configuration')
  let blankPageKeys: string[] = []
  let printablePageKeys: string[] = []
   if (bw) {
    const analysisResponse = await admin.rpc('get_guest_bw_print_analysis_results', args)
    if (analysisResponse.error) logGuestRpcDiagnostic({ rpc: 'get_guest_bw_print_analysis_results', stage: 'rpc_error', error: analysisResponse.error, data: analysisResponse.data, serviceCode: 'bw_print' })
    if (analysisResponse.error?.code === '28000') redirect('/guest/session-ended')
    if (analysisResponse.error) throw new Error('SwiftPress could not load trusted B&W analysis')
    const analysis = parseBwAnalysisResults(analysisResponse.data)
    const stage = !analysis ? 'parser_rejection' : analysis.submission_id !== submissionId ? 'identity_mismatch' : analysis.service_code !== 'bw_print' ? 'service_mismatch' : null
    if (stage && analysisResponse.data != null) logGuestRpcDiagnostic({ rpc: 'get_guest_bw_print_analysis_results', stage, error: null, data: analysisResponse.data, serviceCode: 'bw_print' })
    if (!analysis || stage) throw new Error('SwiftPress could not load trusted B&W analysis')
    blankPageKeys = analysis.files.flatMap((file) => file.analysis?.status === 'completed' ? file.analysis.pages.filter((page) => page.is_blank).map((page) => `${file.file_id}:${page.page_number}`) : [])
    printablePageKeys = analysis.files.flatMap((file) => file.analysis?.status === 'completed' ? file.analysis.pages.filter((page) => !page.is_blank).map((page) => `${file.file_id}:${page.page_number}`) : [])
  }
  let coloredPrintablePageKeys: string[] = []
  if (colored) {
    const analysisResponse = await admin.rpc('get_guest_colored_print_analysis_results', args)
    if (analysisResponse.error) logGuestRpcDiagnostic({ rpc: 'get_guest_colored_print_analysis_results', stage: 'rpc_error', error: analysisResponse.error, data: analysisResponse.data, serviceCode: 'colored_print' })
    if (analysisResponse.error?.code === '28000') redirect('/guest/session-ended')
    if (analysisResponse.error) throw new Error('SwiftPress could not load trusted Colored analysis')
    const analysis = parseColoredAnalysisResults(analysisResponse.data)
    const stage = !analysis ? 'parser_rejection' : analysis.submission_id !== submissionId ? 'identity_mismatch' : analysis.service_code !== 'colored_print' ? 'service_mismatch' : null
    if (stage && analysisResponse.data != null) logGuestRpcDiagnostic({ rpc: 'get_guest_colored_print_analysis_results', stage, error: null, data: analysisResponse.data, serviceCode: 'colored_print' })
    if (!analysis || stage) throw new Error('SwiftPress could not load trusted Colored analysis')
    coloredPrintablePageKeys = analysis.files.flatMap((file) => file.analysis?.status === 'completed' ? file.analysis.pages.filter((page) => !page.is_blank).map((page) => `${file.file_id}:${page.page_number}`) : [])
  }
  const title = bw ? 'B&W Print' : colored ? 'Colored Print' : photo ? 'Photo Print' : 'Book Binding'
  return <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10">
    <div className="mx-auto w-full max-w-5xl">
      <GuestWorkflowProgress
        submissionId={submissionId}
        step="Configuration"
        photo={!!photo}
        backNavigation={<Link href={photo ? `/guest/order/draft/${submissionId}` : `/guest/order/draft/${submissionId}/analysis`} className="mt-8 inline-flex min-h-11 items-center rounded-lg px-2 text-sm font-semibold text-[#315fdc] outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">
          <span aria-hidden="true" className="mr-2">←</span>
          {photo ? 'Back to Files' : 'Back to Analysis'}
        </Link>}
      />
      <header className="mt-7 text-center">
        <p className="text-sm font-bold uppercase tracking-[0.14em] text-teal-700">{title}</p>
        <h1 className="mt-2 text-4xl font-bold tracking-tight text-[#19285f]">Configuration</h1>
        <p className="mt-3 text-lg text-slate-700">Set your {title} preferences. Your Guest branch remains fixed.</p>
      </header>
      {book ? <GuestBookBindingForm configuration={book} /> : null}
      {bw ? <GuestBwPrintForm configuration={bw} blankPageKeys={blankPageKeys} printablePageKeys={printablePageKeys} /> : null}
      {colored ? <GuestColoredPrintForm configuration={colored} printablePageKeys={coloredPrintablePageKeys} /> : null}
      {photo ? <GuestPhotoPrintForm configuration={photo} showPricing={branding!.show_pricing} /> : null}
    </div>
  </main>
}
