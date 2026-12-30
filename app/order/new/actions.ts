'use server'

import { redirect } from '@/web/nav'
import { createPublicClient } from '../../../lib/supabase/public'
import { requireRegisteredCustomerBranch } from '../../../lib/auth/registered-customer-branch'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerDraftPath,
} from '../../../lib/order/registered-customer-submission'

export type ServiceSelectionActionState = {
  status: 'idle' | 'error'
  message: string
}

const canonicalServiceCodePattern =
  /^[a-z0-9_]+$/

function readText(
  formData: FormData,
  name: string,
) {
  const value = formData.get(name)

  return typeof value === 'string'
    ? value
    : ''
}

export async function createRegisteredCustomerDraftAction(
  _previousState: ServiceSelectionActionState,
  formData: FormData,
): Promise<ServiceSelectionActionState> {
  const submittedServiceCodes =
    formData.getAll('serviceCode')
  const serviceCode = readText(
    formData,
    'serviceCode',
  )

  if (
    submittedServiceCodes.length !== 1 ||
    !serviceCode ||
    !canonicalServiceCodePattern.test(
      serviceCode,
    )
  ) {
    return {
      status: 'error',
      message:
        'Select an available SwiftPress service.',
    }
  }

  const [{ supabase, branch }, { data: service, error: serviceError }] = await Promise.all([
    requireRegisteredCustomerBranch(),
    createPublicClient()
      .from('public_service_catalog')
      .select('code, allows_registered_orders')
      .eq('code', serviceCode)
      .eq('allows_registered_orders', true)
      .maybeSingle(),
  ])

  if (serviceError) {
    return {
      status: 'error',
      message:
        'SwiftPress could not start the order. Please try again.',
    }
  }

  if (
    !service ||
    service.code !== serviceCode ||
    service.allows_registered_orders !== true
  ) {
    return {
      status: 'error',
      message:
        'The selected branch or service is no longer available. Please review your selection and try again.',
    }
  }

  const {
    data: submissionId,
    error: submissionError,
  } = await supabase.rpc(
    process.env.SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED === 'true'
      ? 'create_registered_customer_ordering_session'
      : 'create_registered_customer_submission',
    {
      p_branch_id: branch.id,
      p_service_code: serviceCode,
    },
  )

  if (submissionError) {
    if (submissionError.code === '42501') {
      redirect('/auth/error')
    }

    if (
      submissionError.code === 'P0002' ||
      submissionError.code === '55000'
    ) {
      return {
        status: 'error',
        message:
          'The selected branch or service is no longer available. Please review your selection and try again.',
      }
    }

    return {
      status: 'error',
      message:
        'SwiftPress could not start the order. Please try again.',
    }
  }

  const verifiedSubmissionId =
    normalizeRegisteredCustomerSubmissionId(
      submissionId,
    )

  if (!verifiedSubmissionId) {
    return {
      status: 'error',
      message:
        'SwiftPress could not start the order. Please try again.',
    }
  }

  redirect(
    registeredCustomerDraftPath(
      verifiedSubmissionId,
    ),
  )
}
