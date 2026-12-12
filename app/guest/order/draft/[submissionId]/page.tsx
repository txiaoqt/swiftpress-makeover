import { readPhotoPreferences } from '../../../../../lib/order/photo-preferences'
import { ActiveOrderExit } from '../../../../../components/order/active-order-exit'
import { cancelGuestActiveOrderAction } from './cancel-actions'
import { PendingDocumentPreferences } from '../../../../../components/order/pending-document-preferences'
import { readPendingDocumentPreferences } from '../../../../../lib/order/pending-document-preferences'
import { readDocumentFinishingOptions } from '../../../../../lib/order/document-finishing-options'
import { DocumentQuoteCompletion } from '../../../../../components/order/document-quote-completion'
import { completeGuestPhotoQuote, completeGuestDocumentQuote } from './configuration/actions'
import { readWithRecovery } from '../../../../../lib/backend/read-recovery'
import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'

import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import { createAdminClient } from '../../../../../lib/supabase/admin'
import { createClient } from '../../../../../lib/supabase/server'
import { guestServiceLabel } from '../../../../../lib/guest/presentation'
import { randomUUID } from 'node:crypto'
import { UnifiedOrderWorkflow, UnifiedAutoConfiguration, UnifiedOrderCost, UnifiedDraftReadRecovery } from '../../../../../components/order/unified-order-workflow'
import { UnifiedOrderSection } from '../../../../../components/order/unified-order-section'
import { UnifiedGuestProceed } from '../../../../../components/order/unified-guest-proceed'
import { unifiedFileSetKey, unifiedQuoteMatchesConfiguration, unifiedPhotoAuthority, isUnifiedAnalysisIncomplete } from '../../../../../lib/order/unified-order-state'
import { readGuestAnalysisOverview } from '../../../../../lib/guest/guest-analysis-overview'
import { parseRegisteredCustomerBookBindingConfiguration } from '../../../../../lib/order/registered-customer-book-binding-configuration'
import { parseBwPrintConfiguration, parseBwAnalysisResults, parseBwCostPreview } from '../../../../../lib/order/registered-customer-bw-print'
import { parseColoredPrintConfiguration, parseColoredAnalysisResults, parseColoredCostPreview } from '../../../../../lib/order/registered-customer-colored-print'
import { parsePhotoConfiguration, parsePhotoCostPreview } from '../../../../../lib/order/registered-customer-photo-print'
import { parseBookBindingCostPreview, formatPhp } from '../../../../../lib/order/registered-customer-book-binding-cost'
import { consolidateCustomerPageCosts, amountCentavos } from '../../../../../lib/order/customer-page-costs'
import { CustomerPageCostTable } from '../../../../../components/order/customer-page-cost-table'
import { GuestCanonicalPreview } from '../../../canonical-preview'
import { GuestBookBindingForm } from './configuration/book-binding-form'
import { GuestBwPrintForm } from './configuration/bw-print-form'
import { GuestColoredPrintForm } from './configuration/colored-print-form'
import { GuestPhotoPrintForm } from './configuration/photo-print-form'
import { getPublicShopBranding } from '../../../../../lib/public/shop-branding'
import { GuestFileUpload } from './guest-file-upload'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export default async function GuestDraftPage({ params }: { params: Promise<{ submissionId: string }> }) {
  const { submissionId } = await params
  if (!uuidPattern.test(submissionId)) notFound()
  const credentials = await readGuestCredentials()
  if (!credentials) redirect('/guest/session-ended')
  const admin = createAdminClient()
  const { data, error } = await readWithRecovery('get_guest_upload_context', () => admin.rpc('get_guest_upload_context', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_submission_id: submissionId,
  }).abortSignal(AbortSignal.timeout(10_000)))
  if (error?.code === '28000') redirect('/guest/session-ended')
  if (error?.code === 'P0002') notFound()
  if (error) throw new Error('SwiftPress could not load the Guest draft. Please retry.')
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('SwiftPress received an invalid Guest draft response.')
  const submission = data as Record<string, unknown>
  const photoLifecycle = submission.service_code === 'photo_print' && submission.photo_lifecycle_version === 1
  const uploadContext = {
    ...(photoLifecycle ? { photo_lifecycle_version: 1 as const } : {}),
    submission_id: typeof submission.submission_id === 'string' ? submission.submission_id : '',
    maximum_file_size_bytes: typeof submission.maximum_file_size_bytes === 'number' ? submission.maximum_file_size_bytes : 0,
    allowed_extensions: Array.isArray(submission.allowed_extensions) ? submission.allowed_extensions.filter((value): value is string => typeof value === 'string') : [],
    allowed_mime_types: Array.isArray(submission.allowed_mime_types) ? submission.allowed_mime_types.filter((value): value is string => typeof value === 'string') : [],
    can_upload_more: submission.can_upload_more === true,
    files: Array.isArray(submission.files) ? submission.files.filter((file): file is { id: string; original_file_name: string; validation_status: string } => typeof file === 'object' && file !== null && typeof (file as Record<string, unknown>).id === 'string' && typeof (file as Record<string, unknown>).original_file_name === 'string' && typeof (file as Record<string, unknown>).validation_status === 'string') : [],
    pending_removals: Array.isArray(submission.pending_removals) ? submission.pending_removals.filter((file): file is { id: string; file_sequence: number; original_file_name: string } => typeof file === 'object' && file !== null && typeof (file as Record<string, unknown>).id === 'string' && typeof (file as Record<string, unknown>).file_sequence === 'number' && typeof (file as Record<string, unknown>).original_file_name === 'string') : [],
  }
  if (uploadContext.submission_id !== submissionId || uploadContext.maximum_file_size_bytes <= 0 || typeof submission.branch_id !== 'string' || !uuidPattern.test(submission.branch_id)) notFound()
  if (submission.status === 'payment_pending' && typeof submission.configuration_locked_at === 'string') redirect(`/guest/order/draft/${submissionId}/payment`)
  const publicClient = await createClient()
  const [{ data: catalog }, { data: guestBranch, error: branchError }] = await Promise.all([
    publicClient.from('public_service_catalog').select('display_name').eq('code', String(submission.service_code)).maybeSingle(),
    publicClient.from('public_active_branches').select('id, name, address').eq('id', submission.branch_id).maybeSingle(),
  ])
  if (branchError || !guestBranch || guestBranch.id !== submission.branch_id || typeof guestBranch.name !== 'string') throw new Error('SwiftPress could not verify the Guest branch.')
  const title = guestServiceLabel(submission.service_code, catalog?.display_name)
  const photoReady = (photoLifecycle || uploadContext.pending_removals.length === 0) && submission.service_code === 'photo_print' && uploadContext.files.length === 1 && uploadContext.files[0].validation_status === 'valid'
  const documentService = ['bw_print', 'colored_print', 'book_binding'].includes(String(submission.service_code))
  const validatedDocuments = documentService && uploadContext.files.length > 0 && uploadContext.files.every((file) => file.validation_status === 'valid')
  // This is a presentation eligibility hint. The admission action verifies
  // canonical artifacts authoritatively, avoiding a stale page-level read gate.
  const analysisReady = uploadContext.pending_removals.length === 0 && validatedDocuments


  const service = String(submission.service_code) as 'bw_print' | 'colored_print' | 'book_binding' | 'photo_print'
  if (!['bw_print', 'colored_print', 'book_binding', 'photo_print'].includes(service)) notFound()
  const args = { p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: submissionId }
  const sameFiles = (ids: string[]) => unifiedFileSetKey(ids.map(id => ({ id }))) === unifiedFileSetKey(uploadContext.files)
  const overview = analysisReady ? await readGuestAnalysisOverview(credentials, submissionId, admin) : null
  if (overview?.errorCode === '28000') redirect('/guest/session-ended')
  const completed = !!overview?.results && overview.results.submission_id === submissionId && overview.results.service_code === service && overview.results.state === 'completed' && sameFiles(overview.results.files.map(file => file.file_id))
  let ready = photoReady || (validatedDocuments && uploadContext.pending_removals.length === 0)
  let deferredConfiguration = false
  let quotationUnavailable = false
  let form = null
  let quote = null
  let currentConfiguration: unknown = null
  configurationRead: if (ready || service === 'photo_print') {
    let result = service === 'photo_print' ? await readPhotoPreferences(admin, 'guest', args) : await admin.rpc(`get_guest_${service}_${documentService ? 'preferences' : 'configuration'}`, args)
    if (documentService && ['PGRST202','42883'].includes(result.error?.code ?? '')) result = await admin.rpc(`get_guest_${service}_configuration`, args)
    if (result.error?.code === '28000') redirect('/guest/session-ended')
    // A later protected read can observe an additional file before its AFA completes.
    if (documentService && isUnifiedAnalysisIncomplete(result.error)) {
      deferredConfiguration = true
      break configurationRead
    }
    if (result.error) throw new Error('SwiftPress could not load Guest preferences.')
    currentConfiguration = result.data
    if (service === 'bw_print' || service === 'colored_print') {
      const configuration = service === 'bw_print' ? parseBwPrintConfiguration(result.data) : parseColoredPrintConfiguration(result.data)
      const response = completed ? await admin.rpc(`get_guest_${service}_analysis_results`, args) : { data: null, error: null }
      if (response.error?.code === '28000') redirect('/guest/session-ended')
      const analysis = response.error ? null : service === 'bw_print' ? parseBwAnalysisResults(response.data) : parseColoredAnalysisResults(response.data)
      if (isUnifiedAnalysisIncomplete(response.error)) { deferredConfiguration = true; break configurationRead }
      if (!configuration || configuration.submission_id !== submissionId || (completed && (!analysis || analysis.submission_id !== submissionId))) throw new Error('SwiftPress could not verify Guest printing preferences.')
      if (!sameFiles(configuration.files.map(file => file.id)) || (analysis && !sameFiles(analysis.files.map(file => file.file_id)))) {
        deferredConfiguration = true
        break configurationRead
      }
      const blankPageKeys = (analysis?.files ?? []).flatMap(file => file.analysis?.status === 'completed' ? file.analysis.pages.filter(page => page.is_blank).map(page => `${file.file_id}:${page.page_number}`) : [])
      const printablePageKeys = (analysis?.files ?? []).flatMap(file => file.analysis?.status === 'completed' ? file.analysis.pages.filter(page => !page.is_blank).map(page => `${file.file_id}:${page.page_number}`) : [])
      form = service === 'bw_print' ? <GuestBwPrintForm configuration={configuration as ReturnType<typeof parseBwPrintConfiguration> & {}} blankPageKeys={blankPageKeys} printablePageKeys={printablePageKeys} /> : <GuestColoredPrintForm configuration={configuration as ReturnType<typeof parseColoredPrintConfiguration> & {}} printablePageKeys={printablePageKeys} />
    } else if (service === 'book_binding') {
      const configuration = parseRegisteredCustomerBookBindingConfiguration(result.data)
      if (!configuration || configuration.submission_id !== submissionId) throw new Error('SwiftPress could not verify Guest Book Binding preferences.')
      form = <GuestBookBindingForm configuration={configuration} />
    } else {
      const configuration = parsePhotoConfiguration(result.data)
      if (!configuration || configuration.submission_id !== submissionId) throw new Error('SwiftPress could not verify Guest Photo preferences.')
      const branding = await getPublicShopBranding()
      form = <GuestPhotoPrintForm configuration={configuration} showPricing={branding.show_pricing} />
    }
    if (ready && (!documentService || completed)) {
      const preview = await admin.rpc(`get_guest_${service}_cost_preview`, args)
      if (preview.error?.code === '28000') redirect('/guest/session-ended')
      if (documentService && isUnifiedAnalysisIncomplete(preview.error)) { deferredConfiguration = true; break configurationRead }
      if (!preview.error) {
        quote = service === 'bw_print' ? parseBwCostPreview(preview.data) : service === 'colored_print' ? parseColoredCostPreview(preview.data) : service === 'photo_print' ? parsePhotoCostPreview(preview.data) : parseBookBindingCostPreview(preview.data)
        if (!quote || quote.submission_id !== submissionId || quote.service.code !== service) throw new Error('SwiftPress received an inconsistent Guest quotation.')
        if (!sameFiles(quote.files.map(file => file.id))) {
          if (!documentService) throw new Error('SwiftPress received an inconsistent Guest quotation.')
          deferredConfiguration = true
          break configurationRead
        }
        if (quote.branch.id !== submission.branch_id) throw new Error('SwiftPress received an inconsistent quotation branch.')
        if (!unifiedQuoteMatchesConfiguration(currentConfiguration, quote)) {
          if (!documentService) throw new Error('Preferences and quotation changed while loading. Refresh this draft.')
          quotationUnavailable = true
          quote = null
          break configurationRead
        }
        if (quote.is_locked || quote.status === 'payment_pending') redirect(`/guest/order/draft/${submissionId}/payment`)
        const total = amountCentavos(quote.total_amount)
        const lines = quote.cost_items.map(item => amountCentavos(item.line_amount))
        if (total === null || lines.some(line => line === null) || lines.reduce<number>((sum,line) => sum + (line ?? 0), 0) !== total) throw new Error('SwiftPress received inconsistent Guest totals.')
      }
    }
  }
  if (deferredConfiguration) {
    ready = false
    form = null
    quote = null
    currentConfiguration = null
  }
  const pageCosts = quote && ['bw_print', 'colored_print'].includes(service) ? consolidateCustomerPageCosts(quote) : { state: 'legacy' as const }
  quotationUnavailable ||= pageCosts.state === 'invalid'
  // Preserve strict rejection: an unverified quote never renders an amount or enables payment.
  if (quotationUnavailable) quote = null
  const photoConfiguration = service === 'photo_print' ? parsePhotoConfiguration(currentConfiguration) : null
  const photoAuthority = photoConfiguration ? unifiedPhotoAuthority(submission.branch_id,
    photoConfiguration, quote ? parsePhotoCostPreview(quote) : null) : undefined

  const pendingPreferences = !form && documentService ? await readPendingDocumentPreferences(admin, 'guest_document_preferences', args, submissionId, service, submission.branch_id) : null
  const finishingAvailability = !pendingPreferences && !form && ['bw_print','colored_print'].includes(service)
    ? await readDocumentFinishingOptions(admin, 'get_guest_document_finishing_options', args, submissionId, service, submission.branch_id) : null
  return <main className="min-h-screen bg-slate-50 px-[13px] pb-16 pt-6 sm:px-5 sm:pt-7"><div className="mx-auto w-full max-w-[1080px]">
    <nav aria-label="Order setup breadcrumb" className="mb-6 flex flex-wrap items-center gap-2.5 text-[13px] text-slate-600"><Link href="/guest/order/new" className="font-semibold text-[#315fdc] focus-visible:ring-2 focus-visible:ring-blue-600">Choose Service</Link><span aria-hidden="true">/</span><span>{title}</span><span aria-hidden="true">/</span><strong aria-current="page">Order Setup</strong></nav>
    <header className="mb-6 text-center"><p className="text-xs font-bold uppercase tracking-[0.15em] text-slate-600">{title}</p><h1 id="guest-draft-heading" className="mt-1.5 text-[27px] font-bold tracking-tight text-[#19285f] sm:text-[34px]">Order Setup</h1><p className="mt-1.5 text-[15px] leading-6 text-slate-600">Add your files and choose your printing options.</p></header>
    <section className="flex items-center justify-between gap-4 rounded-xl border border-slate-200 bg-white px-5 py-[18px] shadow-sm" aria-label="Printing branch"><div><p className="text-[11px] font-bold uppercase tracking-[0.13em] text-slate-500">Printing branch</p><p className="mt-1 font-bold text-[#19285f]">{guestBranch.name}</p><p className="mt-1 text-sm text-slate-600">Fixed to this Guest QR session</p></div><span className="shrink-0 rounded-full bg-[#eaf0ff] px-3 py-1.5 text-xs font-bold text-[#315fdc]">Fixed branch</span></section>
    {documentService && completed && form && !quote && !!(currentConfiguration as { paper_size?: string } | null)?.paper_size ? <DocumentQuoteCompletion scope={JSON.stringify([submissionId,currentConfiguration,overview])} complete={completeGuestDocumentQuote.bind(null,submissionId,service)} /> : null}
      {service==='photo_print'&&photoReady&&photoConfiguration?.selected_option_code&&!quote?<DocumentQuoteCompletion scope={JSON.stringify([submissionId,photoConfiguration])} complete={completeGuestPhotoQuote.bind(null,submissionId)}/>:null}
      <UnifiedOrderWorkflow key={`${submissionId}:${service}`} revision={randomUUID()} hasSavedConfiguration={documentService ? !!(currentConfiguration as { paper_size?: string } | null)?.paper_size : !!quote} documentScope={documentService ? { role: 'guest', submissionId, service } : undefined} photo={photoAuthority}>
      <GuestFileUpload key={documentService ? unifiedFileSetKey(uploadContext.files) : submissionId} context={uploadContext} unified exclusiveUploads={process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true'} serviceCode={service} canProceedToAnalysis={analysisReady} photoReady={photoReady} cancelAction={null} />
      {deferredConfiguration ? <UnifiedDraftReadRecovery /> : quotationUnavailable ? <UnifiedDraftReadRecovery reason="quotation" /> : null}
      {form ? <UnifiedOrderSection step={2} title={service === 'photo_print' ? 'Photo Print Preferences' : 'Print Preferences'} description="Choose your printing options."><UnifiedAutoConfiguration key={service === 'photo_print' ? 'photo' : ready ? 'ready' : 'pending'} explicitSave={documentService || service === 'photo_print'}><div className="[&_section]:mt-0 [&_section]:border-0 [&_section]:p-0 [&_section]:shadow-none [&_form]:mt-0">{form}</div></UnifiedAutoConfiguration></UnifiedOrderSection> : <PendingDocumentPreferences actor="guest" id={submissionId} service={service} contract={pendingPreferences} finishingAvailability={finishingAvailability} />}
      {ready && documentService ? <details className="mt-[18px] rounded-xl border border-slate-200 bg-white p-4"><summary className="order-disclosure min-h-11 cursor-pointer font-semibold text-[#19285f]">Preview your print-ready files</summary><GuestCanonicalPreview files={uploadContext.files} /></details> : null}
      <UnifiedOrderCost payable={ready && !!quote} submissionId={submissionId} service={service} action={<UnifiedGuestProceed submissionId={submissionId} service={service} />}>
        {quote && <>{pageCosts.state === 'consolidated' ? <CustomerPageCostTable costs={pageCosts} /> : <div className="overflow-x-auto"><table className="w-full text-left text-xs sm:text-sm"><thead className="bg-[#c7d4ff] text-[11px] uppercase text-[#19285f]"><tr><th className="p-3">Description</th><th className="p-3 text-right">Quantity</th><th className="p-3 text-right">Amount</th></tr></thead><tbody className="divide-y divide-slate-200">{quote.cost_items.map(item => <tr key={item.id}><td className="break-words p-3 font-medium text-[#19285f]">{item.description}</td><td className="p-3 text-right">{item.quantity}</td><td className="p-3 text-right font-bold text-[#19285f]">{formatPhp(item.line_amount)}</td></tr>)}</tbody></table></div>}<div className="mt-5 flex justify-between border-t border-slate-200 pt-5 text-xl font-bold text-[#19285f]"><span>Total Amount</span><span>{formatPhp(quote.total_amount)}</span></div></>}
      </UnifiedOrderCost>
      <div className="mx-auto mt-3 max-w-[540px]"><ActiveOrderExit submissionId={submissionId} kind="cancel" label="Cancel order" destination="/guest/session-ended" cancelAction={cancelGuestActiveOrderAction} className="min-h-12 w-full rounded-xl border border-slate-300 bg-white px-5 py-3 text-sm font-semibold text-slate-700 hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-600" /></div>

    </UnifiedOrderWorkflow>
  </div></main>
}
