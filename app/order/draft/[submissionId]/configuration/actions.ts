'use server'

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

type ConfigurationField =
  | 'paper_size'
  | 'quantity'
  | 'book_title_line_count'
  | 'book_name_count'

export type SaveBookBindingConfigurationResult =
  | {
      status: 'success'
      configuration: RegisteredCustomerBookBindingConfiguration
      reviewPath: string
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

  const { error: mutationError } = await supabase.rpc(
    'set_registered_customer_book_binding_configuration',
    {
      p_submission_id: normalizedSubmissionId,
      p_paper_size: paperSize,
      p_quantity: quantity,
      p_book_title_line_count: titleLineCount,
      p_book_name_count: nameCount,
    },
  )

  if (mutationError) {
    return {
      status: 'unavailable',
      message: 'Configuration could not be saved. Please try again.',
    }
  }

  const { data, error: readError } = await supabase.rpc(
    'get_registered_customer_book_binding_configuration',
    { p_submission_id: normalizedSubmissionId },
  )
  const configuration = readError
    ? null
    : parseRegisteredCustomerBookBindingConfiguration(data)

  if (
    !configuration ||
    configuration.submission_id !== normalizedSubmissionId
  ) {
    return {
      status: 'unavailable',
      message: 'Configuration was saved but could not be refreshed. Reload this page to continue.',
    }
  }

  const { data: previewData, error: previewError } = await supabase.rpc(
    'calculate_registered_customer_book_binding_cost',
    { p_submission_id: normalizedSubmissionId },
  )

  if (previewError || !parseBookBindingCostPreview(previewData)) {
    return {
      status: 'unavailable',
      message: 'Configuration was saved, but the authoritative cost could not be calculated. Please try again.',
    }
  }

  return {
    status: 'success',
    configuration,
    reviewPath: registeredCustomerReviewPath(normalizedSubmissionId),
  }
}
