'use server'

import { documentCostDisplay, type DocumentCostDisplay } from '../../../../../lib/order/document-cost-display'
import { finishingSaveError, isPhysicalFinishing } from '@/lib/order/finishing-semantics'

import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { parseBookBindingCostPreview } from '../../../../../lib/order/registered-customer-book-binding-cost'
import {
  isBookBindingPaperSize,
  parseRegisteredCustomerBookBindingConfiguration,
  postgresIntegerMaximum,
  postgresSmallintMaximum,
  type RegisteredCustomerBookBindingConfiguration,
} from '../../../../../lib/order/registered-customer-book-binding-configuration'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerReviewPath,
} from '../../../../../lib/order/registered-customer-submission'
import { isBwPaperSize, parseBwCostPreview, parseBwPrintConfiguration } from '../../../../../lib/order/registered-customer-bw-print'
import { isColoredPaperSize, isColoredPaperStock, isValidColoredStockSize, parseColoredAnalysisResults, parseColoredCostPreview, parseColoredPrintConfiguration, type ColoredPaperStock } from '../../../../../lib/order/registered-customer-colored-print'
import { logRegisteredOrderRpcDiagnostic } from '../../../../../lib/order/registered-order-rpc-diagnostic'

function analysisPending(error: {code?:string;message?:string}|null) { return error?.code === '55000' && ['SwiftPress B&W analysis is incomplete','SwiftPress Colored analysis is incomplete','SwiftPress Book Binding analysis is incomplete'].includes(error.message ?? '') }

type DocumentService = 'bw_print' | 'colored_print' | 'book_binding'
type CustomerDb = Awaited<ReturnType<typeof requireRegisteredCustomer>>['supabase']

async function saveAndQuote(supabase: CustomerDb, service: DocumentService,
  args: { p_submission_id: string; [key: string]: unknown }) {
  const result = await supabase.rpc('save_and_quote_customer_document', { ...args, p_service: service })
  // PostgREST rejected the call before execution. Never replay a failed or
  // uncertain write, including an undefined function inside the wrapper.
  if (result.error?.code === 'PGRST202') {
    const id = { p_submission_id: args.p_submission_id }
    const saved = await supabase.rpc(`set_registered_customer_${service}_configuration`, args)
    let read = saved
    if (saved.error) return { data: null, error: saved.error, previewData: null, previewError: null, pending: false }
    if (service === 'book_binding') {
      read = await supabase.rpc('get_registered_customer_book_binding_preferences', id)
      if (['PGRST202','42883'].includes(read.error?.code ?? '')) {
        read = await supabase.rpc('get_registered_customer_book_binding_configuration', id)
      }
      if (read.error) return { data: null, error: null, previewData: null, previewError: null, pending: false }
    }
    const preview = await supabase.rpc(`calculate_registered_customer_${service}_cost`, id)
    return { data: read.data, error: null, previewData: preview.data, previewError: preview.error, pending: analysisPending(preview.error) }
  }
  const value = result.data
  const valid = typeof value?.pending === 'boolean' && (!value.pending || (value.quote === null && !value.pricing_error))
  const previewError = value?.pricing_error ? { code: value.pricing_error, message: 'Cost calculation failed' } : null
  return { data: valid ? value.configuration : null, error: result.error, previewData: value?.quote, previewError, pending: valid && value.pending, verified: valid && value.verified === true }
}

type ConfigurationField =
  | 'paper_size'
  | 'quantity'
  | 'book_title_line_count'
  | 'book_name_count'

export type SaveBookBindingConfigurationResult =
  | {
      status: 'success'
      configuration: RegisteredCustomerBookBindingConfiguration
      preview?: DocumentCostDisplay; reviewPath: string
    }
  | {
      status: 'invalid'
      fieldErrors: Partial<Record<ConfigurationField, string>>
    }
  | {
      status: 'unavailable'
      message: string
    }

type SubmittedConfiguration = {
  paper_size?: unknown
  quantity?: unknown
  book_title_line_count?: unknown
  book_name_count?: unknown
}

function parseIntegerText(value: unknown) {
  if (typeof value !== 'string' || !/^(0|[1-9][0-9]*)$/.test(value)) {
    return null
  }

  const parsed = Number(value)
  return Number.isSafeInteger(parsed) ? parsed : null
}

export async function saveRegisteredCustomerBookBindingConfiguration(
  submissionId: unknown,
  submitted: SubmittedConfiguration,
): Promise<SaveBookBindingConfigurationResult> {
  const normalizedSubmissionId =
    normalizeRegisteredCustomerSubmissionId(submissionId)

  if (!normalizedSubmissionId) {
    return {
      status: 'unavailable',
      message: 'This Book Binding configuration is unavailable.',
    }
  }

  const { supabase } = await requireRegisteredCustomer()
  const fieldErrors: Partial<Record<ConfigurationField, string>> = {}
  const paperSize = submitted?.paper_size
  const quantity = parseIntegerText(submitted?.quantity)
  const titleLineCount = parseIntegerText(submitted?.book_title_line_count)
  const nameCount = parseIntegerText(submitted?.book_name_count)

  if (!isBookBindingPaperSize(paperSize)) {
    fieldErrors.paper_size = 'Select a paper size.'
  }

  if (quantity === null || quantity < 1 || quantity > postgresIntegerMaximum) {
    fieldErrors.quantity =
      `Copies must be a whole number from 1 to ${postgresIntegerMaximum}.`
  }

  if (
    titleLineCount === null ||
    titleLineCount < 0 ||
    titleLineCount > postgresSmallintMaximum
  ) {
    fieldErrors.book_title_line_count =
      `Title lines must be a whole number from 0 to ${postgresSmallintMaximum}.`
  }

  if (
    nameCount === null ||
    nameCount < 0 ||
    nameCount > postgresSmallintMaximum
  ) {
    fieldErrors.book_name_count =
      `Names must be a whole number from 0 to ${postgresSmallintMaximum}.`
  }

  if (Object.keys(fieldErrors).length > 0) {
    return { status: 'invalid', fieldErrors }
  }

  const { data, error: mutationError, previewData, previewError, pending, verified } = await saveAndQuote(
    supabase, 'book_binding',
    {
      p_submission_id: normalizedSubmissionId,
      p_paper_size: paperSize,
      p_quantity: quantity,
      p_book_title_line_count: titleLineCount,
      p_book_name_count: nameCount,
    },
  )

  if (mutationError) {
    logRegisteredOrderRpcDiagnostic({ rpc: 'set_registered_customer_book_binding_configuration', stage: 'rpc_error', error: { code: mutationError.code }, data: null })
    return {
      status: 'unavailable',
      message: 'Configuration could not be saved. Please try again.',
    }
  }

  const configuration = parseRegisteredCustomerBookBindingConfiguration(data)

  if (
    !configuration ||
    configuration.submission_id !== normalizedSubmissionId
  ) {
    return {
      status: 'unavailable',
      message: 'Configuration was saved but could not be refreshed. Reload this page to continue.',
    }
  }

  if (pending) return { status: 'success', configuration, reviewPath: registeredCustomerReviewPath(normalizedSubmissionId) }
  const quote = parseBookBindingCostPreview(previewData)
  if (previewError || !quote) {
    return {
      status: 'unavailable',
      message: 'Configuration was saved, but the authoritative cost could not be calculated. Please try again.',
    }
  }

  return {
    status: 'success',
    configuration,
    preview: documentCostDisplay(configuration, quote, verified),
    reviewPath: registeredCustomerReviewPath(normalizedSubmissionId),
  }
}

export async function saveRegisteredCustomerBwPrintConfiguration(
  submissionId: unknown,
  submitted: {
    paper_size: unknown
    paper_stock?: unknown
    quantity: unknown
    finishing_code: unknown
    folder_quantity: unknown
    lamination_targets: unknown
  },
): Promise<{ status: 'success'; preview?: DocumentCostDisplay; reviewPath: string } | { status: 'error'; message: string }> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  const quantity = parseIntegerText(submitted.quantity)
  const folderQuantity = submitted.folder_quantity === null ? null : parseIntegerText(submitted.folder_quantity)
  const finishing = submitted.finishing_code
  if (!normalized || !isBwPaperSize(submitted.paper_size) || quantity === null || quantity < 1 || quantity > postgresIntegerMaximum || !['none', 'staple', 'folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short'].includes(String(finishing)) || !Array.isArray(submitted.lamination_targets)) {
    return { status: 'error', message: 'Review the B&W print preferences and try again.' }
  }
  if (((finishing === 'folder' || isPhysicalFinishing(finishing)) && (folderQuantity === null || folderQuantity < 1 || folderQuantity > postgresIntegerMaximum)) || (!(finishing === 'folder' || isPhysicalFinishing(finishing)) && folderQuantity !== null)) {
    return { status: 'error', message: 'Enter a valid Folder quantity.' }
  }
  const targets = submitted.lamination_targets.map((target) => {
    if (!target || typeof target !== 'object') return null
    const value = target as Record<string, unknown>
    if (typeof value.file_id !== 'string' || !Number.isSafeInteger(value.page_number) || Number(value.page_number) < 1 || !Number.isSafeInteger(value.quantity) || Number(value.quantity) < 1 || Number(value.quantity) > quantity) return null
    return { file_id: value.file_id, page_number: value.page_number, quantity: value.quantity }
  })
  if (submitted.lamination_targets.some((target) => target && typeof target === 'object' && 'quantity' in target && (!Number.isSafeInteger((target as { quantity: unknown }).quantity) || Number((target as { quantity: unknown }).quantity) < 1 || Number((target as { quantity: unknown }).quantity) > quantity))) {
    return { status: 'error', message: 'Lamination quantity must be a whole number from 1 through Copies.' }
  }
  if (targets.some((target) => !target) || (finishing === 'lamination') !== (targets.length > 0)) {
    return { status: 'error', message: 'Select valid Lamination pages and quantities.' }
  }
  const { supabase } = await requireRegisteredCustomer()
  const { data, error, previewData, previewError, pending, verified } = await saveAndQuote(supabase, 'bw_print', {
    p_submission_id: normalized, p_paper_size: submitted.paper_size, p_quantity: quantity,
    p_finishing_code: finishing, p_folder_quantity: folderQuantity, p_lamination_targets: targets,
  })
  if (error) logRegisteredOrderRpcDiagnostic({ rpc: 'set_registered_customer_bw_print_configuration', stage: 'rpc_error', error: { code: error.code }, data: null, serviceCode: 'bw_print' })
  const stockMessage = finishingSaveError(error?.message)
  if (stockMessage) return { status: 'error', message: stockMessage }
  if (error?.message.includes('Lamination targets must be printable')) return { status: 'error', message: 'Blank pages are skipped and cannot be selected for lamination.' }
  if (error?.message.includes('Lamination quantity is invalid')) return { status: 'error', message: 'Lamination quantity must be a whole number from 1 through Copies.' }
  if (error?.message.includes('Lamination target analysis is unavailable') || error?.message.includes('Lamination targets are invalid')) return { status: 'error', message: 'This page is not currently available for lamination. Refresh the analysis results and try again.' }
  const configuration = parseBwPrintConfiguration(data)
  if (error || !configuration) return { status: 'error', message: 'B&W preferences could not be saved. Please try again.' }
  if (pending) return { status: 'success', reviewPath: registeredCustomerReviewPath(normalized) }
  if (previewError) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'calculate_registered_customer_bw_print_cost', stage: 'rpc_error',
      error: previewError, data: previewData, serviceCode: 'bw_print',
    })
    return { status: 'error', message: 'Preferences were saved, but the trusted cost could not be calculated. Please try again.' }
  }
  const quote = parseBwCostPreview(previewData)
  if (!quote) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'calculate_registered_customer_bw_print_cost', stage: 'parser_rejection',
      error: null, data: previewData, serviceCode: 'bw_print',
    })
    return { status: 'error', message: 'Preferences were saved, but the trusted cost could not be calculated. Please try again.' }
  }
  return { status: 'success', preview: documentCostDisplay(configuration, quote, verified), reviewPath: registeredCustomerReviewPath(normalized) }
}

export async function saveRegisteredCustomerColoredPrintConfiguration(
  submissionId: unknown,
  submitted: {
    paper_size: unknown
    paper_stock: unknown
    quantity: unknown
    finishing_code: unknown
    folder_quantity: unknown
    lamination_targets: unknown
  },
): Promise<{ status: 'success'; preview?: DocumentCostDisplay; reviewPath: string } | { status: 'error'; message: string }> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  const quantity = parseIntegerText(submitted.quantity)
  const folderQuantity = submitted.folder_quantity === null ? null : parseIntegerText(submitted.folder_quantity)
  const finishing = submitted.finishing_code
  if (!normalized || !isColoredPaperSize(submitted.paper_size) || (submitted.paper_stock !== null && !isColoredPaperStock(submitted.paper_stock)) || !isValidColoredStockSize(submitted.paper_stock as ColoredPaperStock | null, submitted.paper_size) || quantity === null || quantity < 1 || quantity > postgresIntegerMaximum || !['none', 'staple', 'folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short'].includes(String(finishing)) || !Array.isArray(submitted.lamination_targets)) {
    return { status: 'error', message: 'Review the Colored Print preferences and try again.' }
  }
  if (((finishing === 'folder' || isPhysicalFinishing(finishing)) && (folderQuantity === null || folderQuantity < 1 || folderQuantity > postgresIntegerMaximum)) || (!(finishing === 'folder' || isPhysicalFinishing(finishing)) && folderQuantity !== null)) {
    return { status: 'error', message: 'Enter a valid Folder quantity.' }
  }
  const targets = submitted.lamination_targets.map((target) => {
    if (!target || typeof target !== 'object') return null
    const value = target as Record<string, unknown>
    if (typeof value.file_id !== 'string' || !Number.isSafeInteger(value.page_number) || Number(value.page_number) < 1 || !Number.isSafeInteger(value.quantity) || Number(value.quantity) < 1 || Number(value.quantity) > quantity) return null
    return { file_id: value.file_id, page_number: value.page_number, quantity: value.quantity }
  })
  if (submitted.lamination_targets.some((target) => target && typeof target === 'object' && (!Number.isSafeInteger((target as { quantity?: unknown }).quantity) || Number((target as { quantity: unknown }).quantity) < 1 || Number((target as { quantity: unknown }).quantity) > quantity))) {
    return { status: 'error', message: 'Lamination quantity must be a whole number from 1 through Copies.' }
  }
  if (targets.some((target) => !target) || (finishing === 'lamination') !== (targets.length > 0)) return { status: 'error', message: 'Select valid Lamination pages and quantities.' }
  const { supabase } = await requireRegisteredCustomer()
  if (targets.length > 0) {
    const analysisResponse = await supabase.rpc('get_registered_customer_colored_print_analysis_results', { p_submission_id: normalized })
    const analysis = analysisResponse.error ? null : parseColoredAnalysisResults(analysisResponse.data)
    const unavailableMessage = 'This page is not currently available for lamination. Refresh the analysis results and try again.'
    if (!analysis || analysis.submission_id !== normalized) return { status: 'error', message: unavailableMessage }
    for (const target of targets) {
      if (!target) return { status: 'error', message: unavailableMessage }
      const files = analysis.files.filter((file) => file.file_id === target.file_id)
      if (files.length !== 1 || files[0].analysis?.status !== 'completed') return { status: 'error', message: unavailableMessage }
      const pages = files[0].analysis.pages.filter((page) => page.page_number === target.page_number)
      if (pages.length !== 1) return { status: 'error', message: unavailableMessage }
      if (pages[0].is_blank) return { status: 'error', message: 'Blank pages are skipped and cannot be selected for lamination.' }
    }
  }
  const { data, error, previewData, previewError, pending, verified } = await saveAndQuote(supabase, 'colored_print', {
    p_submission_id: normalized, p_paper_size: submitted.paper_size, p_paper_stock: submitted.paper_stock, p_quantity: quantity,
    p_finishing_code: finishing, p_folder_quantity: folderQuantity, p_lamination_targets: targets,
  })
  if (error) logRegisteredOrderRpcDiagnostic({ rpc: 'set_registered_customer_colored_print_configuration', stage: 'rpc_error', error: { code: error.code }, data: null, serviceCode: 'colored_print' })
  const stockMessage = finishingSaveError(error?.message)
  if (stockMessage) return { status: 'error', message: stockMessage }
  if (error?.message.includes('Lamination targets must be printable')) return { status: 'error', message: 'This page is not currently available for lamination. Refresh the analysis results and try again.' }
  const configuration = parseColoredPrintConfiguration(data)
  if (error || !configuration) return { status: 'error', message: 'Colored Print preferences could not be saved. Please try again.' }
  if (pending) return { status: 'success', reviewPath: registeredCustomerReviewPath(normalized) }
  if (previewError) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'calculate_registered_customer_colored_print_cost', stage: 'rpc_error',
      error: previewError, data: previewData, serviceCode: 'colored_print',
    })
    return { status: 'error', message: 'Preferences were saved, but the trusted cost could not be calculated. Please try again.' }
  }
  const quote = parseColoredCostPreview(previewData)
  if (!quote) {
    logRegisteredOrderRpcDiagnostic({
      rpc: 'calculate_registered_customer_colored_print_cost', stage: 'parser_rejection',
      error: null, data: previewData, serviceCode: 'colored_print',
    })
    return { status: 'error', message: 'Preferences were saved, but the trusted cost could not be calculated. Please try again.' }
  }
  return { status: 'success', preview: documentCostDisplay(configuration, quote, verified), reviewPath: registeredCustomerReviewPath(normalized) }
}

/** Completes only the existing protected quote after analysis has finished. */
export async function completeRegisteredDocumentQuote(submissionId:string,service:string):Promise<boolean> {
  const id=normalizeRegisteredCustomerSubmissionId(submissionId)
  if(!id||!['bw_print','colored_print','book_binding'].includes(service))return false
  const {supabase}=await requireRegisteredCustomer()
  const result=await supabase.rpc(`calculate_registered_customer_${service}_cost`,{p_submission_id:id})
  if(result.error)return false
  const quote=service==='bw_print'?parseBwCostPreview(result.data):service==='colored_print'?parseColoredCostPreview(result.data):parseBookBindingCostPreview(result.data)
  return !!quote&&quote.submission_id===id&&quote.service.code===service
}
