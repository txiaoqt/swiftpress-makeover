import { completeRegisteredPhotoQuote } from './photo-actions'
import { readWithRecovery } from '../../../../lib/backend/read-recovery'
import { readPhotoPreferences } from '../../../../lib/order/photo-preferences'
import { PendingDocumentPreferences } from '../../../../components/order/pending-document-preferences'
import { parsePendingDocumentPreferences, readPendingDocumentPreferences } from '../../../../lib/order/pending-document-preferences'
import { readDocumentFinishingOptions } from '../../../../lib/order/document-finishing-options'
import { DocumentQuoteCompletion } from '../../../../components/order/document-quote-completion'
import { completeRegisteredDocumentQuote } from './configuration/actions'

import { randomUUID } from 'node:crypto'
import { readRegisteredCustomerPaymentState } from './payment/actions'
import { UnifiedOrderWorkflow, DocumentFileControls, UnifiedAutoConfiguration, UnifiedOrderCost, UnifiedDraftReadRecovery } from '../../../../components/order/unified-order-workflow'
import { UnifiedOrderSection } from '../../../../components/order/unified-order-section'
import { unifiedFileSetKey, unifiedQuoteMatchesConfiguration, unifiedPhotoAuthority, unifiedTarpaulinAuthority, isUnifiedAnalysisIncomplete } from '../../../../lib/order/unified-order-state'
import { registeredCustomerAnalysisObservationState } from '../../../../lib/order/registered-customer-analysis-observation'
import { parseRegisteredCustomerAnalysisStatus } from '../../../../lib/order/registered-customer-analysis-status'
import { parseBwPrintConfiguration, parseBwAnalysisResults, parseBwCostPreview } from '../../../../lib/order/registered-customer-bw-print'
import { parseColoredPrintConfiguration, parseColoredAnalysisResults, parseColoredCostPreview } from '../../../../lib/order/registered-customer-colored-print'
import { parseRegisteredCustomerBookBindingConfiguration } from '../../../../lib/order/registered-customer-book-binding-configuration'
import { parseBookBindingCostPreview } from '../../../../lib/order/registered-customer-book-binding-cost'
import { parsePhotoCostPreview, type PhotoCostPreview } from '../../../../lib/order/registered-customer-photo-print'
import { parseTarpaulinCatalog, parseTarpaulinCost } from '../../../../lib/order/registered-customer-tarpaulin'
import { consolidateCustomerPageCosts, amountCentavos } from '../../../../lib/order/customer-page-costs'
import { ItemizedLines } from '../../../../components/order/itemized-lines'
import { CanonicalPdfPreview } from '../../../../components/order/canonical-pdf-preview'
import { SecureArtifactPreview } from '../../../../components/order/secure-artifact-preview'
import { TarpaulinInstructions } from '../../../../components/order/tarpaulin-instructions'
import { BwPrintConfigurationForm } from './configuration/bw-print-configuration-form'
import { BookBindingConfigurationForm } from './configuration/book-binding-configuration-form'
import { TarpaulinConfigurationForm } from './configuration/tarpaulin-configuration-form'
import Link from '@/web/link'
import { notFound, redirect } from '@/web/nav'
import { CustomerHeader } from '../../../../components/layout/customer-branding-header'
import { requireRegisteredCustomer } from '../../../../lib/auth/registered-customer'
import { warmDocumentServices } from '../../../../lib/order/warm-document-services'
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
  // Supplied only by the worker for the transaction that created this draft.
  initial?: {
    id: string; upload: unknown; branch: PublicBranch; service: PublicService
    preferences: unknown; prices: unknown
  }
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
  params, initial,
}: DraftUploadPageProps) {
  const { supabase, customerId } = await requireRegisteredCustomer()
  const { submissionId: routeSubmissionId } = await params
  const submissionId =
    normalizeRegisteredCustomerSubmissionId(
      routeSubmissionId,
    )

  if (!submissionId) {
    notFound()
  }

  if (initial && initial.id !== submissionId) notFound()
  const [{ data, error }, branding] = await Promise.all([
    initial ? { data: initial.upload, error: null }
      : supabase.rpc('get_registered_customer_upload_context', { p_submission_id: submissionId }),
    getPublicShopBranding(),
  ])

  if (error) {
    if (error.code === 'P0002') {
      notFound()
    }

    if (error.code === '42501') {
      redirect('/auth/error')
    }

    if (error.code === '55000') {
      const payment = await readRegisteredCustomerPaymentState(submissionId)
      if (payment) redirect(`/order/draft/${submissionId}/payment`)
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

  const documentService = ['bw_print', 'colored_print', 'book_binding'].includes(context.service_code)
  if (documentService && !context.files.length && !context.pending_removals.length) {
    warmDocumentServices()
  }
  const validFiles = (context.photo_lifecycle_version === 1 || context.pending_removals.length === 0) && context.files.length > 0 && context.files.every(file => file.validation_status === 'valid')
  const args = { p_submission_id: submissionId }
  const sameFiles = (ids: string[]) => unifiedFileSetKey(ids.map(id => ({ id }))) === unifiedFileSetKey(context.files)
  const statusRead = documentService && validFiles
    ? readWithRecovery('get_registered_customer_file_analysis_status', () =>
        supabase.rpc('get_registered_customer_file_analysis_status', args))
    : Promise.resolve(null)
  const analysisRead = statusRead.then(async result => {
    const status = result && !result.error ? parseRegisteredCustomerAnalysisStatus(result.data) : null
    const analyzed = !!status && status.submission_id === submissionId &&
      sameFiles(status.files.map(file => file.file_id)) &&
      status.files.every(file => file.analysis?.status === 'completed')
    const details = analyzed && ['bw_print', 'colored_print'].includes(context.service_code)
      ? await supabase.rpc(`get_registered_customer_${context.service_code}_analysis_results`, args)
      : null
    return { status, analyzed, details }
  })
  const readPending = () => {
    if (!initial) return readPendingDocumentPreferences(supabase, 'registered_document_preferences',
      args, submissionId, context.service_code, context.branch_id)
    const parsed = parsePendingDocumentPreferences(initial.preferences, submissionId, context.service_code, context.branch_id)
    if (!parsed) throw new Error('SwiftPress could not verify saved print preferences.')
    return parsed
  }
  const [branchResult, serviceResult, documentPreferences, pricing, analysisState, initialPending, photoConfiguration] =
    await Promise.all([
      initial ? { data: initial.branch, error: null } : supabase
        .from('public_active_branches')
        .select('id, name, address')
        .eq('id', context.branch_id)
        .maybeSingle(),
      initial ? { data: initial.service, error: null } : supabase
        .from('public_service_catalog')
        .select(
          'code, display_name, allows_registered_orders',
        )
        .eq('code', context.service_code)
        .eq('allows_registered_orders', true)
        .maybeSingle(),
      // Both protected projections depend only on the authorized draft.
      // Keep the file-set and configuration checks below before using either.
      documentService && validFiles
        ? supabase.rpc(`get_registered_customer_${context.service_code}_preferences`, args)
        : null,
      ['bw_print', 'colored_print'].includes(context.service_code)
        ? (initial ? { data: initial.prices, error: null } : supabase.rpc('customer_finishing_prices')) : null,
      analysisRead,
      documentService && !validFiles ? readPending() : null,
      context.service_code === 'photo_print'
        ? (initial ? { data: initial.preferences, error: null } : readPhotoPreferences(supabase, 'registered', args))
        : null,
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

  const parsedPhotoConfiguration = photoConfiguration && !photoConfiguration.error
    ? parsePhotoConfiguration(photoConfiguration.data)
    : null
  if (context.service_code === 'photo_print' && (!parsedPhotoConfiguration || (initial && parsedPhotoConfiguration.photo_preferences_version !== 1))) {
    throw new Error('SwiftPress could not load the Photo Print configuration.')
  }



  const { status, analyzed, details: documentAnalysis } = analysisState
  // Keep the same revision-checked editor mounted through validation and analysis.
  let ready = validFiles && (!documentService || analyzed)
  let deferredConfiguration = false
  let quotationUnavailable = false
  let form = null
  let quote = null
  let currentConfiguration: unknown = null
  configurationRead: if (ready) {
    const code = context.service_code
    const configurationRpc = code === 'tarpaulin_printing' ? 'get_registered_customer_tarpaulin_configuration' : `get_registered_customer_${code}_configuration`
    const analysisResult = analyzed && documentAnalysis ? documentAnalysis : { data: null, error: null }
    let configurationResult = code === 'photo_print'
      ? photoConfiguration!
      : documentPreferences ?? await supabase.rpc(configurationRpc, args)
    if (documentService && ['PGRST202','42883'].includes(configurationResult.error?.code ?? '')) configurationResult = await supabase.rpc(configurationRpc, args)
    // A later protected read can observe an additional file before its AFA completes.
    if (documentService && isUnifiedAnalysisIncomplete(configurationResult.error)) {
      deferredConfiguration = true
      break configurationRead
    }
    if (configurationResult.error) throw new Error('SwiftPress could not load the authoritative configuration.')
    currentConfiguration = configurationResult.data
    if (code === 'bw_print' || code === 'colored_print') {
      const configuration = code === 'bw_print' ? parseBwPrintConfiguration(configurationResult.data) : parseColoredPrintConfiguration(configurationResult.data)
      const analysis = analysisResult.error ? null : code === 'bw_print' ? parseBwAnalysisResults(analysisResult.data) : parseColoredAnalysisResults(analysisResult.data)
      if (isUnifiedAnalysisIncomplete(analysisResult.error)) { deferredConfiguration = true; break configurationRead }
      if (!configuration || configuration.submission_id !== submissionId || (analyzed && (!analysis || analysis.submission_id !== submissionId))) throw new Error('SwiftPress could not verify current printing preferences.')
      if (!sameFiles(configuration.files.map(file => file.id)) || (analysis && !sameFiles(analysis.files.map(file => file.file_id)))) {
        deferredConfiguration = true
        break configurationRead
      }
      const blankPageKeys = (analysis?.files ?? []).flatMap(file => file.analysis?.status === 'completed' ? file.analysis.pages.filter(page => page.is_blank).map(page => `${file.file_id}:${page.page_number}`) : [])
      const printablePageKeys = (analysis?.files ?? []).flatMap(file => file.analysis?.status === 'completed' ? file.analysis.pages.filter(page => !page.is_blank).map(page => `${file.file_id}:${page.page_number}`) : [])
      form = <BwPrintConfigurationForm key={unifiedFileSetKey(context.files)} initialConfiguration={configuration} blankPageKeys={blankPageKeys} printablePageKeys={printablePageKeys} />
    } else if (code === 'book_binding') {
      const configuration = parseRegisteredCustomerBookBindingConfiguration(configurationResult.data)
      if (!configuration || configuration.submission_id !== submissionId) throw new Error('SwiftPress could not verify Book Binding preferences.')
      form = <div className="rounded-lg border border-[#d8def1] bg-[#edf0ff] p-5"><BookBindingConfigurationForm key={unifiedFileSetKey(context.files)} initialConfiguration={configuration} /></div>
    } else if (code === 'photo_print') {
      form = <PhotoPrintSetup configuration={parsedPhotoConfiguration!} showPricing={branding!.show_pricing} />
    } else {
      const catalog = parseTarpaulinCatalog(configurationResult.data)
      if (!catalog || catalog.submission_id !== submissionId) throw new Error('SwiftPress could not verify Tarpaulin preferences.')
      form = <TarpaulinConfigurationForm catalog={catalog} fileId={context.files[0]?.id ?? null} />
    }
    // A new document has no saved price inputs yet. Its automatic save will
    // calculate and verify the first quote in the same database transaction.
    if (documentService && (!analyzed || !(currentConfiguration as { paper_size?: string | null }).paper_size)) {
      break configurationRead
    }
    const previewResult = await supabase.rpc(code === 'tarpaulin_printing' ? 'get_registered_customer_tarpaulin_cost_preview' : `get_registered_customer_${code}_cost_preview`, args)
    if (documentService && isUnifiedAnalysisIncomplete(previewResult.error)) { deferredConfiguration = true; break configurationRead }
    if (!previewResult.error) {
      quote = code === 'bw_print' ? parseBwCostPreview(previewResult.data) : code === 'colored_print' ? parseColoredCostPreview(previewResult.data) : code === 'book_binding' ? parseBookBindingCostPreview(previewResult.data) : code === 'photo_print' ? parsePhotoCostPreview(previewResult.data) : parseTarpaulinCost(previewResult.data)
      if (!quote || quote.submission_id !== submissionId || quote.service.code !== code) throw new Error('SwiftPress received an inconsistent quotation.')
      if (quote.branch.id !== context.branch_id) throw new Error('SwiftPress received an inconsistent quotation branch.')
      if (!sameFiles(quote.files.map(file => 'id' in file ? file.id : file.file_id))) {
        deferredConfiguration = true
        break configurationRead
      }
      if (!unifiedQuoteMatchesConfiguration(currentConfiguration, quote)) {
        quotationUnavailable = true
        quote = null
        break configurationRead
      }
      if (quote.is_locked || quote.status === 'payment_pending') redirect(`/order/draft/${submissionId}/payment`)
      // Check supplied line totals, without deriving prices from browser rates.
      const total = amountCentavos(quote.total_amount)
      const lines = quote.cost_items.map(item => amountCentavos(item.line_amount))
      if (total === null || lines.some(line => line === null) || lines.reduce<number>((sum, line) => sum + (line ?? 0), 0) !== total) throw new Error('SwiftPress received inconsistent quotation totals.')
    }
  }
  if (deferredConfiguration) {
    ready = false
    form = null
    quote = null
    currentConfiguration = null
  }
  const documentContext = documentService && analyzed && ready && !quotationUnavailable
    ? { branch: context.branch_id, files: unifiedFileSetKey(context.files) } : undefined
  const pageCosts = quote && (context.service_code === 'bw_print' || context.service_code === 'colored_print') ? consolidateCustomerPageCosts(quote) : { state: 'legacy' as const }
  quotationUnavailable ||= pageCosts.state === 'invalid'
  // Preserve strict rejection: an unverified quote never renders an amount or enables payment.
  if (quotationUnavailable) quote = null
  const tarpaulinCatalog = context.service_code === 'tarpaulin_printing' && ready ? parseTarpaulinCatalog(currentConfiguration) : null

  const pendingPreferences = !form && documentService
    ? (validFiles ? await readPending() : initialPending)
    : null
  const finishingAvailability = !pendingPreferences && !form && ['bw_print','colored_print'].includes(context.service_code)
    ? await readDocumentFinishingOptions(supabase, 'get_registered_customer_document_finishing_options', { p_submission_id: submissionId }, submissionId, context.service_code, context.branch_id) : null
  return <div className="font-inter">
    <CustomerHeader variant="order" showBranchLink={false} activeSubmissionId={submissionId} />
    <main className="customer-order-setup min-h-screen bg-slate-50 px-4 pb-10 pt-4 sm:pb-16 sm:px-5 sm:pt-7">
      <div className="mx-auto w-full max-w-[1080px]">
        <nav aria-label="Order setup breadcrumb" className="hidden sm:flex mb-4 flex-wrap sm:mb-6 items-center gap-x-1.5 gap-y-0 sm:gap-2.5 text-[13px] text-slate-600">
          <ActiveOrderExit submissionId={submissionId} kind="main" label="Main" className="min-h-11 rounded font-semibold text-[#315fdc] focus-visible:ring-2 focus-visible:ring-blue-600" />
          <span aria-hidden="true">/</span>
          <ActiveOrderExit submissionId={submissionId} kind="choose-service" className="min-h-11 rounded font-semibold text-[#315fdc] focus-visible:ring-2 focus-visible:ring-blue-600" />
          <span aria-hidden="true">/</span><span>{serviceResult.data.display_name.trim()}</span><span aria-hidden="true">/</span><strong aria-current="page">Order Setup</strong>
        </nav>
        <ActiveOrderExit submissionId={submissionId} kind="choose-service" label="← Back to services" className="mb-1 min-h-11 text-sm font-semibold text-[#315fdc] sm:hidden" />
        <header className="mb-4 text-left sm:mb-6 sm:text-center"><p className="text-xs font-bold uppercase tracking-[0.15em] text-slate-600">{serviceResult.data.display_name.trim()}</p><h1 className="mt-1.5 text-[27px] font-bold tracking-tight text-[#19285f] sm:text-[34px]">Order Setup</h1><p className="mt-1.5 text-[15px] leading-6 text-slate-600">Add your files and choose your printing options.</p></header>
        {documentService && analyzed && form && !quote && !!(currentConfiguration as { paper_size?: string } | null)?.paper_size ? <DocumentQuoteCompletion scope={JSON.stringify([submissionId,currentConfiguration,status])} complete={completeRegisteredDocumentQuote.bind(null,submissionId,context.service_code)} /> : null}
        {context.service_code==='photo_print'&&validFiles&&parsedPhotoConfiguration?.selected_option_code&&!quote?<DocumentQuoteCompletion scope={JSON.stringify([submissionId,parsedPhotoConfiguration])} complete={completeRegisteredPhotoQuote.bind(null,submissionId)}/>:null}
          <UnifiedOrderWorkflow key={`${customerId}:${submissionId}:${context.service_code}`} revision={randomUUID()} hasSavedConfiguration={documentService ? !!(currentConfiguration as { paper_size?: string } | null)?.paper_size : !!quote} documentScope={documentService ? { role: 'registered', submissionId, service: context.service_code, context: quotationUnavailable ? undefined : documentContext, prices: pricing?.error ? undefined : pricing?.data } : undefined} photo={context.service_code === 'photo_print' ? unifiedPhotoAuthority(context.branch_id, parsedPhotoConfiguration!, ready ? quote as PhotoCostPreview | null : null) : undefined} tarpaulin={tarpaulinCatalog ? unifiedTarpaulinAuthority(context.branch_id, tarpaulinCatalog, quote as ReturnType<typeof parseTarpaulinCost>, context.files) : undefined}>
          <DocumentFileControls><RegisteredCustomerFileUpload customerId={customerId} key={`${customerId}:${documentService ? unifiedFileSetKey(context.files) : context.file_count}:${context.next_storage_object_name ?? 'full'}`} context={context} unified
            initialCompletionConfirmed={analyzed && !!form && !deferredConfiguration && !quotationUnavailable}
            initialAnalysisState={status ? registeredCustomerAnalysisObservationState(status) : 'idle'} analysisFiles={status?.files} cardHeader={(                <div key="printing-branch" className="printing-branch flex flex-col gap-3 rounded-xl border border-slate-200 bg-white px-5 py-[18px] shadow-sm sm:flex-row sm:items-center sm:justify-between">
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
              </div>)} cardFooter={null} cancelAction={null} /></DocumentFileControls>
          {deferredConfiguration ? <UnifiedDraftReadRecovery /> : quotationUnavailable ? <UnifiedDraftReadRecovery reason="quotation" /> : null}
          {form ? <UnifiedOrderSection step={2} title={context.service_code === 'photo_print' ? 'Photo Print Preferences' : context.service_code === 'tarpaulin_printing' ? 'Tarpaulin Preferences' : 'Print Preferences'} description="Choose your printing options."><UnifiedAutoConfiguration key={context.service_code === 'photo_print' ? 'photo' : 'ready'} explicitSave={documentService || context.service_code === 'photo_print'}>{form}</UnifiedAutoConfiguration></UnifiedOrderSection> : documentService ? <PendingDocumentPreferences actor="registered" id={submissionId} service={context.service_code} contract={pendingPreferences} finishingAvailability={finishingAvailability} /> : context.service_code === 'photo_print' ? <UnifiedOrderSection step={2} title="Photo Print Preferences" description="Configure your package or loose prints while the image is validated."><UnifiedAutoConfiguration key="photo" explicitSave><PhotoPrintSetup configuration={parsedPhotoConfiguration!} showPricing={branding!.show_pricing} /></UnifiedAutoConfiguration></UnifiedOrderSection> : <UnifiedOrderSection step={2} title="Tarpaulin Preferences" description="Choose your tarpaulin options after adding a file."><p className="text-sm text-slate-600">Add and validate your artwork to load the current options.</p></UnifiedOrderSection>}
          {validFiles ? <details className="mt-[18px] min-w-0 rounded-xl border border-slate-200 bg-white p-4"><summary className="order-disclosure min-h-11 cursor-pointer font-semibold text-[#19285f] focus-visible:ring-2 focus-visible:ring-blue-600">Preview your print-ready files</summary>{context.files.map(file => <div key={file.id}>{context.service_code === 'tarpaulin_printing' && ['png', 'jpg', 'jpeg'].includes(file.extension) ? <SecureArtifactPreview fileId={file.id} fileName={file.original_file_name} mimeType={file.mime_type} centeredOpenAction /> : context.service_code !== 'photo_print' ? <CanonicalPdfPreview fileId={file.id} fileName={file.original_file_name} /> : <p className="break-words py-3 text-sm">{file.original_file_name}</p>}</div>)}</details> : null}
          <UnifiedOrderCost mobileTotal={quote?.total_amount ?? null} documentContext={quotationUnavailable ? undefined : documentContext} payable={ready && !!quote} submissionId={submissionId} service={context.service_code}>
            {quote && <>
              {'photo_configuration' in quote ? <div className="mb-4 rounded-lg bg-[#edf0ff] p-4 text-sm"><strong>{quote.photo_configuration.option_name}</strong><p>{quote.photo_configuration.dimensions} · {quote.photo_configuration.material_display_name} · {quote.photo_configuration.total_physical_pieces} pieces</p>{quote.photo_configuration.components.map(component => <p key={component.size_code}>{component.quantity} × {component.display_name} per set · {component.total_quantity} total</p>)}{quote.photo_configuration.name_to_display && <p>Name to Display: {quote.photo_configuration.name_to_display}</p>}</div> : null}
              {'configuration' in quote ? <TarpaulinInstructions configuration={quote.configuration} /> : null}
              <ItemizedLines quote={quote} pageCosts={pageCosts} />
            </>}
          </UnifiedOrderCost>
          <div className="mx-auto mt-3 max-w-[540px]">                <ActiveOrderExit
                key="cancel order"
                submissionId={submissionId}
                kind="cancel"
                label="Cancel"
                  className="flex min-h-11 w-full items-center justify-center rounded-lg border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 outline-none transition-colors hover:border-red-300 hover:bg-red-50 hover:text-red-700 active:border-red-400 active:bg-red-100 active:text-red-800 focus-visible:border-red-400 focus-visible:bg-red-50 focus-visible:text-red-700 focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2"
                /></div>
        </UnifiedOrderWorkflow>
      </div>
    </main>
  </div>
}
